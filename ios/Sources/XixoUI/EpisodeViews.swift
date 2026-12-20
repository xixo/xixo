import SwiftUI
import UniformTypeIdentifiers
import XixoKit

struct EpisodeLine: View {
    let episode: Episode
    let show: Podcast
    let connection: Connection
    var about: String?
    var lines = 1
    let changed: () async -> Void
    let failed: (String) -> Void

    private let music = Music.shared
    private let shelf = Shelf.shared

    init(_ episode: Episode, of show: Podcast, connection: Connection, about: String? = nil, lines: Int = 1,
         changed: @escaping () async -> Void, failed: @escaping (String) -> Void) {
        self.episode = episode
        self.show = show
        self.connection = connection
        self.about = about
        self.lines = lines
        self.changed = changed
        self.failed = failed
    }

    private var here: Bool { music.track?.spot?.episode == episode.id }

    private var line: String {
        [show.title, episode.publishedAt?.formatted(.relative(presentation: .named)), episode.listened]
            .compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NavigationLink(value: EpisodePage(episode: episode, show: show)) {
                HStack(alignment: .top, spacing: 12) {
                    AlbumCover(path: show.artUrl, connection: connection, glyph: 20, symbol: "mic")
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(episode.title).font(.body.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            if shelf.holds(episode.id) {
                                Image(systemName: "arrow.down.circle.fill").accessibilityLabel("Downloaded")
                            }
                            Text(line).lineLimit(1)
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        if let about {
                            Text(about).font(.subheadline).foregroundStyle(.secondary)
                                .lineLimit(lines == 0 ? nil : lines).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { play() } label: {
                Image(systemName: here && music.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(here && music.playing ? "Pause" : "Play") \(episode.title)")
        }
        .contextMenu { EpisodeActions(episode: episode, connection: connection, changed: changed, failed: failed) }
    }

    private func play() {
        if here, music.failure == nil {
            music.toggle()
        } else {
            Task { await music.play(episode, of: show, connection: connection) }
        }
    }
}

struct EpisodePage: Hashable {
    let episode: Episode
    let show: Podcast
}

struct EpisodeActions: View {
    let episode: Episode
    let connection: Connection
    let changed: () async -> Void
    let failed: (String) -> Void

    private let shelf = Shelf.shared

    var body: some View {
        Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
            act { _ = try await connection.run(Operations.playNext, .init(id: episode.id)) }
        }
        if shelf.holds(episode.id) {
            Button("Remove download", systemImage: "trash") { shelf.remove(episode.id) }
        } else {
            Button("Download", systemImage: "arrow.down.circle") {
                Task {
                    await shelf.fetch(episode, connection: connection)
                    if let why = shelf.failure { failed(why) }
                }
            }
            .disabled(shelf.fetching.contains(episode.id))
        }
        if episode.finished {
            Button("Mark as not played", systemImage: "circle") { mark(false) }
        } else {
            Button("Mark as played", systemImage: "checkmark.circle") { mark(true) }
        }
    }

    private func mark(_ finished: Bool) {
        Task {
            await shelf.keep(.init(episodeId: episode.id, seconds: 0, finished: finished), connection: connection)
            await changed()
        }
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
                await changed()
            } catch {
                failed(error.localizedDescription)
            }
        }
    }
}

struct UpNextView: View {
    let connection: Connection

    @State private var episodes: [Episode] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var refused: String?
    private let shelf = Shelf.shared

    var body: some View {
        List {
            if let failure { Text(failure).foregroundStyle(.red) }
            ForEach(episodes) { episode in
                if let show = episode.podcast {
                    EpisodeLine(episode, of: show, connection: connection, changed: load) { refused = $0 }
                        .swipeActions {
                            Button("Played", systemImage: "checkmark") { played(episode) }.tint(.green)
                        }
                }
            }
            Section {
                Toggle("Keep the next \(Shelf.most) on this device", isOn: Binding(get: { shelf.keepsUpNext }, set: { shelf.keepUpNext($0, connection: connection) }))
            } footer: {
                Text(shelf.size > 0 ? "They download over Wi-Fi and go away when you finish them. Episodes use \(shelf.size.formatted(.byteCount(style: .file)))." : "They download over Wi-Fi and go away when you finish them.")
            }
        }
        .listStyle(.plain)
        .overlay {
            if !loaded, episodes.isEmpty { ProgressView() }
            if loaded, episodes.isEmpty, failure == nil {
                ContentUnavailableView("Nothing is up next", systemImage: "mic", description: Text("New episodes of the shows you follow appear here."))
            }
        }
        .navigationTitle("Up next")
        .inlineTitle()
        .task {
            episodes = shelf.coming(from: connection.origin)
            await load()
        }
        .onChange(of: Music.shared.kept) { Task { await load() } }
        .refreshable { await load() }
        .alert("That did not work", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } }), presenting: refused) { _ in
            Button("OK") { shelf.failureSeen() }
        } message: { Text($0) }
    }

    private func played(_ episode: Episode) {
        episodes.removeAll { $0.id == episode.id }
        Task {
            await shelf.keep(.init(episodeId: episode.id, seconds: 0, finished: true), connection: connection)
            await load()
        }
    }

    private func load() async {
        do {
            episodes = try await shelf.upNext(connection)
            failure = nil
            Task { await shelf.tidy(connection) }
        } catch {
            guard !Task.isCancelled else { return }
            if episodes.isEmpty { failure = error.localizedDescription }
        }
        loaded = true
    }
}

struct CatchUpView: View {
    let episodes: [Episode]
    let connection: Connection

    @State private var refused: String?

    static func told(_ episodes: [Episode]) -> [Episode] {
        let week = Date().addingTimeInterval(-7 * 86_400)
        return episodes.filter { $0.gist != nil && ($0.publishedAt ?? .distantPast) > week }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(Self.told(episodes)) { episode in
                    if let show = episode.podcast {
                        EpisodeLine(episode, of: show, connection: connection, about: episode.gist, lines: 0, changed: {}) { refused = $0 }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("This week")
        .inlineTitle()
        .alert("That did not work", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } }), presenting: refused) { _ in
            Button("OK") {}
        } message: { Text($0) }
    }
}

struct EpisodeView: View {
    let page: EpisodePage
    let connection: Connection

    @State private var detail: EpisodeDetail?
    @State private var moments: [Moment] = []
    @State private var refused: String?
    private let music = Music.shared
    private let shelf = Shelf.shared

    private var episode: Episode { page.episode }
    private var here: Bool { music.track?.spot?.episode == episode.id }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                head
                if let gist = detail?.gist { part("In one minute") { Text(gist) } }
                if let chapters = detail?.chapters, !chapters.isEmpty {
                    part("Chapters") { ChapterRows(chapters: chapters, now: here ? detail?.chapter(at: music.time) : nil, pick: play) }
                }
                if !moments.isEmpty {
                    NavigationLink {
                        TranscriptView(moments: moments, page: page, connection: connection).playerBar(in: .podcasts)
                    } label: {
                        HStack {
                            Text("Transcript").font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if let notes = episode.description { part("Notes") { Text(notes).foregroundStyle(.secondary).textSelection(.enabled) } }
            }
            .padding(16)
        }
        .navigationTitle("")
        .inlineTitle()
        .task {
            detail = shelf.detail(episode.id)
            if let fresh = try? await connection.run(Operations.episodeDetail, .init(id: episode.id)).episode { detail = fresh }
        }
        .task { moments = (try? await connection.run(Operations.moments, .init(id: episode.id)).episode?.moments) ?? [] }
        .alert("That did not work", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } }), presenting: refused) { _ in
            Button("OK") { shelf.failureSeen() }
        } message: { Text($0) }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AlbumCover(path: page.show.artUrl, connection: connection, glyph: 28, symbol: "mic").frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    NavigationLink(value: page.show) { Text(page.show.title).font(.subheadline.weight(.semibold)) }.buttonStyle(.plain)
                    Text([episode.publishedAt?.formatted(date: .abbreviated, time: .omitted), episode.listened].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Text(episode.title).font(.title2.bold())
            HStack(spacing: 8) {
                Button { here && music.failure == nil ? music.toggle() : play(from: nil) } label: {
                    Label(here && music.playing ? "Pause" : "Play", systemImage: here && music.playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(.quaternary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Menu { EpisodeActions(episode: episode, connection: connection, changed: {}) { refused = $0 } } label: {
                    Group {
                        if shelf.fetching.contains(episode.id) { ProgressView() } else { Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)) }
                    }
                    .frame(width: 40, height: 40)
                    .background(.quaternary, in: Circle())
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More")
            }
        }
    }

    private func part(_ name: String, @ViewBuilder _ body: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.headline)
            body()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func play(from moment: Double?) {
        Task { await music.play(episode, of: page.show, from: moment, connection: connection) }
    }
}

struct ChapterRows: View {
    let chapters: [Chapter]
    let now: Chapter?
    let pick: (Double?) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(chapters) { chapter in
                Button { pick(chapter.at) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Scrubber.clock(chapter.at)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).frame(width: 58, alignment: .leading)
                        Text(chapter.title).fontWeight(chapter == now ? .semibold : .regular).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if chapter == now { Image(systemName: "speaker.wave.2.fill").font(.footnote) }
                    }
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chapter == now ? .isSelected : [])
            }
        }
    }
}

struct TranscriptView: View {
    let moments: [Moment]
    let page: EpisodePage
    let connection: Connection

    @State private var query = ""
    private let music = Music.shared

    private var shown: [Moment] {
        let words = query.lowercased().split(separator: " ")
        return words.isEmpty ? moments : moments.filter { held in words.allSatisfy { held.words.lowercased().contains($0) } }
    }

    private var now: String? {
        guard music.track?.spot?.episode == page.episode.id else { return nil }
        return moments.last { $0.at <= music.time }?.id
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { moment in
                        Button {
                            Task { await music.play(page.episode, of: page.show, from: moment.at, connection: connection) }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(Scrubber.clock(moment.at)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                                Text(moment.words).foregroundStyle(now == nil || now == moment.id ? .primary : .secondary).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(moment.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            .overlay { if shown.isEmpty { ContentUnavailableView.search(text: query) } }
            .task { if let now { reader.scrollTo(now, anchor: .center) } }
        }
        .searchable(text: $query, prompt: "Find in this episode")
        .navigationTitle("Transcript")
        .inlineTitle()
    }
}

struct ShowImporter: ViewModifier {
    @Binding var shown: Bool
    let connection: Connection
    let done: () async -> Void

    @State private var said: String?

    private static let kinds = [UTType(filenameExtension: "opml"), .xml].compactMap { $0 }

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $shown, allowedContentTypes: Self.kinds) { result in
                Task { await read(result) }
            }
            .alert("Import shows", isPresented: Binding(get: { said != nil }, set: { if !$0 { said = nil } }), presenting: said) { _ in
                Button("OK") {}
            } message: { Text($0) }
    }

    private func read(_ result: Result<URL, Error>) async {
        do {
            let file = try result.get()
            let open = file.startAccessingSecurityScopedResource()
            defer { if open { file.stopAccessingSecurityScopedResource() } }
            let opml = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            let count = try await connection.run(Operations.importPodcasts, .init(opml: opml)).importPodcasts.count
            said = count == 0 ? "You already follow every show in that file." : "xixo now follows \(count) more \(count == 1 ? "show" : "shows"). Their episodes appear over the next few minutes."
            await done()
        } catch {
            said = error.localizedDescription
        }
    }
}

struct SkippedNote: View {
    let music: Music

    var body: some View {
        if music.skipped != nil {
            HStack(spacing: 12) {
                Text("Skipped an ad")
                Button("Play it") { music.playSkipped() }.fontWeight(.semibold).buttonStyle(.plain)
            }
            .font(.footnote)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(.white.opacity(0.2), in: Capsule())
            .transition(.opacity)
        }
    }
}

struct EpisodeTools: View {
    let music: Music
    let connection: Connection?

    @State private var showing: Sheet?

    private enum Sheet: String, Identifiable {
        case chapters, upNext
        var id: String { rawValue }
    }

    var body: some View {
        HStack(spacing: 4) {
            if let chapters = music.detail?.chapters, !chapters.isEmpty {
                tool("list.bullet", "Chapters") { showing = .chapters }
            }
            Menu {
                if let sleep = music.sleep {
                    Section(said(sleep)) { Button("Turn off the sleep timer") { music.nap(nil) } }
                }
                Section("Stop playing") {
                    Button("At the end of this episode") { music.nap(.episodeEnd) }
                    ForEach(Music.naps, id: \.self) { minutes in
                        Button("In \(minutes) minutes") { music.nap(.at(Date().addingTimeInterval(Double(minutes) * 60))) }
                    }
                }
            } label: {
                glyph(music.sleep == nil ? "moon.zzz" : "moon.zzz.fill")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(music.sleep.map(said) ?? "Sleep timer")
            if connection != nil { tool("text.line.first.and.arrowtriangle.forward", "Up next") { showing = .upNext } }
        }
        .sheet(item: $showing) { sheet in
            NavigationStack {
                switch sheet {
                case .chapters:
                    ScrollView {
                        ChapterRows(chapters: music.detail?.chapters ?? [], now: music.detail?.chapter(at: music.time)) { at in
                            if let at { music.seek(to: at) }
                            showing = nil
                        }
                        .padding(.horizontal, 16)
                    }
                    .navigationTitle("Chapters")
                    .inlineTitle()
                case .upNext:
                    if let connection { UpNextView(connection: connection).podcastDestinations(connection) }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func said(_ sleep: Music.Sleep) -> String {
        switch sleep {
        case .episodeEnd: "Stops at the end of this episode"
        case .at(let moment): "Stops at \(moment.formatted(date: .omitted, time: .shortened))"
        }
    }

    private func tool(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { glyph(symbol) }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

extension View {
    func podcastDestinations(_ connection: Connection) -> some View {
        navigationDestination(for: EpisodePage.self) { EpisodeView(page: $0, connection: connection).playerBar(in: .podcasts) }
            .navigationDestination(for: Podcast.self) { PodcastView(show: $0, connection: connection).playerBar(in: .podcasts) }
    }
}
