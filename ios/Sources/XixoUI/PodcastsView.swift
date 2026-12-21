import SwiftUI
import XixoKit

struct PodcastsView: View {
    let query: String
    let connection: Connection
    let find: () -> Void
    let counted: (Int) -> Void

    @State private var shows: [Podcast] = []
    @State private var loaded = false
    @State private var found: [FoundPodcast] = []
    @State private var foundFor: String?
    @State private var silent: String?
    @State private var asked: String?
    @State private var opening: String?
    @State private var failure: String?
    @State private var refused: String?
    @State private var opened: Podcast?
    @State private var followed: [String: Podcast] = [:]
    @State private var coming: [Episode] = []
    @State private var said: [Moment] = []
    @State private var importing = false
    @State private var top: [FoundPodcast] = []
    @State private var categories: [PodcastCategory] = []
    @State private var category: String?
    @State private var countries: [(code: String, name: String)] = []
    @State private var topFailure: String?
    @AppStorage("podcastCountry") private var country = Locale.current.region?.identifier.lowercased() ?? "us"

    private static let shortList = 4
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var link: Bool { FoundPodcast.isLink(typed) }
    private var searching: Bool { !typed.isEmpty && !link }

    private var shown: [Podcast] {
        let words = typed.lowercased().split(separator: " ")
        return shows.filter { show in
            let held = "\(show.title) \(show.author ?? "")".lowercased()
            return words.allSatisfy { held.contains($0) }
        }
    }

    private var elsewhere: [FoundPodcast] {
        let here = Set(shown.map(\.id))
        return found.filter { $0.podcastId.map(here.contains) != true }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if link { linked }
                if let failure { note(failure).foregroundStyle(.red) }
                if searching {
                    if !shown.isEmpty { heading("Your shows") }
                    ForEach(shown) { show in
                        line(show.title, by: show.author, art: show.artUrl, open: { opened = show }) {}
                    }
                    heard
                    results
                } else {
                    if !coming.isEmpty { upNext }
                    if !coming.isEmpty, !shows.isEmpty { heading("Your shows") }
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(shows) { show in
                            NavigationLink(value: show) { card(show) }
                                .buttonStyle(.plain)
                        }
                    }
                    if typed.isEmpty { topShows }
                }
                if loaded, typed.isEmpty { start }
            }
            .padding(16)
        }
        .overlay {
            if !loaded, !searching { ProgressView() }
        }
        .alert("That show could not be opened", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } }), presenting: refused) { _ in
            Button("OK") {}
        } message: { reason in
            Text(reason)
        }
        .navigationDestination(item: $opened) { show in
            PodcastView(show: show, connection: connection).playerBar(on: "show:\(show.id)")
        }
        .modifier(ShowImporter(shown: $importing, connection: connection, done: load))
        .onAppear { Task { await load() } }
        .onChange(of: Music.shared.kept) { Task { await loadComing() } }
        .refreshable { await load() }
        .task(id: searching ? typed : "") { await search() }
        .task(id: "\(country)|\(category ?? "")") { await loadTop() }
    }

    @ViewBuilder
    private var start: some View {
        if shows.isEmpty {
            note("No podcasts yet. Find a show by name, or paste its link. xixo saves each new episode to your storage.")
        }
        HStack(spacing: 8) {
            pill("Find a show", symbol: "magnifyingglass", action: find)
            pill("Import shows", symbol: "square.and.arrow.down") { importing = true }
        }
    }

    private var upNext: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                heading("Up next")
                Spacer()
                NavigationLink {
                    UpNextView(connection: connection).playerBar()
                } label: {
                    Text("See all").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).frame(height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ForEach(coming.prefix(Self.shortList)) { episode in
                if let show = episode.podcast {
                    EpisodeLine(episode, of: show, connection: connection, changed: loadComing) { refused = $0 }
                }
            }
            if !CatchUpView.told(coming).isEmpty {
                NavigationLink {
                    CatchUpView(episodes: coming, connection: connection).playerBar()
                } label: {
                    label("Catch me up", symbol: "text.alignleft")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var topShows: some View {
        HStack {
            heading("Top shows")
            Spacer()
            Menu {
                Picker("Country", selection: $country) {
                    ForEach(countries, id: \.code) { held in
                        Text(held.name).tag(held.code)
                    }
                }
            } label: {
                label(countryName(country), symbol: "globe")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Country, \(countryName(country))")
        }
        .padding(.top, 8)
        if !categories.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Choice(name: "All", on: category == nil) { category = nil }
                    ForEach(categories) { kind in
                        Choice(name: kind.name, on: category == kind.id) { category = kind.id }
                    }
                }
            }
            .scrollClipDisabled()
        }
        if let topFailure {
            note(topFailure)
        } else if top.isEmpty, categories.isEmpty {
            ProgressView().frame(maxWidth: .infinity)
        }
        ForEach(top) { show in foundLine(show) }
    }

    private func foundLine(_ show: FoundPodcast) -> some View {
        line(show.title, by: show.author, art: show.artUrl, busy: opening == show.address) {
            if let held = shows.first(where: { $0.id == show.podcastId }) ?? followed[show.address] {
                opened = held
            } else {
                Task { await open(show.address) }
            }
        } action: {
            if !shows.contains(where: { $0.id == show.podcastId }) { follow(show.address, name: show.title) }
        }
    }

    private func countryName(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code.uppercased()) ?? code.uppercased()
    }

    private func loadTop() async {
        do {
            let answer = try await connection.run(Operations.topPodcasts, .init(country: country, category: category))
            top = answer.topPodcasts
            categories = answer.podcastCategories
            if countries.isEmpty {
                countries = answer.podcastCountries.map { ($0, countryName($0)) }.sorted { $0.name < $1.name }
            }
            if !answer.podcastCountries.contains(country) { country = "us" }
            topFailure = nil
        } catch is CancellationError {
        } catch {
            top = []
            topFailure = error.localizedDescription
        }
    }

    @ViewBuilder
    private var heard: some View {
        if !said.isEmpty {
            heading("Said in episodes")
            ForEach(said) { moment in
                if let episode = moment.episode, let show = episode.podcast {
                    Button {
                        Task { await Music.shared.play(episode, of: show, from: moment.at, connection: connection) }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(moment.words).lineLimit(3).multilineTextAlignment(.leading)
                            Text("\(Scrubber.clock(moment.at)) · \(episode.title) · \(show.title)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Plays from this moment")
                }
            }
        }
    }

    private var linked: some View {
        HStack(spacing: 12) {
            Text(typed).font(.subheadline).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if opening == typed {
                ProgressView().frame(width: 72, height: 36)
            } else {
                pill("Open") { Task { await open(typed) } }
            }
            follow(typed, name: "this link")
        }
    }

    @ViewBuilder
    private var results: some View {
        heading("Shows")
        if foundFor != typed {
            ProgressView().frame(maxWidth: .infinity)
        } else if let silent {
            note(silent)
        } else if elsewhere.isEmpty {
            note(found.isEmpty ? "No show matches that." : "No other show matches that.")
        } else {
            ForEach(elsewhere) { show in foundLine(show) }
        }
    }

    private func line(_ title: String, by author: String?, art: String?, busy: Bool = false, open: @escaping () -> Void,
                      @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    AlbumCover(path: art, connection: connection, glyph: 22, symbol: "mic")
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.body.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        if let author {
                            Text(author).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if busy { ProgressView() }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(title)")
            action()
        }
    }

    private func follow(_ address: String, name: String) -> some View {
        Group {
            if asked == address {
                ProgressView().frame(width: 72, height: 36)
            } else if followed[address] != nil {
                pill("Following") {}
                    .disabled(true)
                    .accessibilityLabel("Following \(name)")
            } else {
                pill("Follow") { Task { await follow(address) } }
                    .disabled(asked != nil)
                    .accessibilityLabel("Follow \(name)")
            }
        }
    }

    private func pill(_ name: String, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(name, symbol: symbol) }.buttonStyle(.plain)
    }

    private func label(_ name: String, symbol: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(name)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(.quaternary, in: Capsule())
        .contentShape(Capsule())
    }

    private func heading(_ name: String) -> some View {
        Text(name).font(.headline)
    }

    private func note(_ said: String) -> some View {
        Text(said).font(.subheadline).foregroundStyle(.secondary)
    }

    private func card(_ show: Podcast) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            AlbumCover(path: show.artUrl, connection: connection, symbol: "mic")
            Text(show.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            if let line = show.latestAt?.formatted(.relative(presentation: .named)) ?? show.author {
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
    }

    private func search() async {
        guard searching else { return }
        let term = typed
        guard foundFor != term || silent != nil else { return }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        async let spoken = connection.run(Operations.said, .init(term: term)).saidInEpisodes
        do {
            let answer = try await connection.run(Operations.foundPodcasts, .init(term: term)).foundPodcasts
            guard !Task.isCancelled else { return }
            found = answer
            silent = nil
        } catch {
            guard !Task.isCancelled else { return }
            found = []
            silent = error.localizedDescription
        }
        foundFor = term
        let words = (try? await spoken) ?? []
        if !Task.isCancelled { said = words }
    }

    private func follow(_ address: String) async {
        guard asked == nil else { return }
        asked = address
        defer { asked = nil }
        do {
            followed[address] = try await connection.run(Operations.followPodcast, .init(address: address)).followPodcast.podcast
            await load()
        } catch {
            refused = error.localizedDescription
        }
    }

    private func open(_ address: String) async {
        guard opening == nil else { return }
        opening = address
        defer { opening = nil }
        do {
            opened = try await connection.run(Operations.openPodcast, .init(address: address)).openPodcast.podcast
        } catch {
            refused = error.localizedDescription
        }
    }

    private func loadComing() async {
        if coming.isEmpty { coming = Shelf.shared.coming(from: connection.origin) }
        if let found = try? await Shelf.shared.upNext(connection) { coming = found }
        Task { await Shelf.shared.tidy(connection) }
    }

    private func load() async {
        Task { await loadComing() }
        do {
            shows = try await connection.run(Operations.podcasts, Empty()).podcasts
            counted(shows.count)
            failure = nil
        } catch is CancellationError {
            return
        } catch {
            failure = error.localizedDescription
        }
        loaded = true
    }
}

struct PodcastView: View {
    let show: Podcast
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @State private var episodes: [Episode] = []
    @State private var about: String?
    @State private var art: String?
    @State private var looks = 0
    @State private var trouble: String?
    @State private var following = true
    @State private var changing = false
    @State private var saved = false
    @State private var limit = Self.page
    @State private var loaded = false
    @State private var failure: String?
    @State private var refused: Refused?
    @State private var passed = false
    private static let page = 50
    private static let coverLooks = 5
    private let music = Music.shared

    private struct Refused {
        let title: String
        let reason: String
    }

    private struct Wanted: Hashable {
        let saved: Bool
        let limit: Int
        let saving: Bool
    }

    private var cover: String? { art ?? show.artUrl }

    private var shown: Podcast {
        Podcast(id: show.id, title: show.title, author: show.author, artUrl: cover, following: following, latestAt: show.latestAt)
    }

    private var saving: Bool { episodes.contains { $0.standing == .saving } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                ForEach(episodes) { episode in
                    row(episode)
                }
                if let failure {
                    note(failure)
                } else if !loaded {
                    ProgressView().frame(maxWidth: .infinity).padding(32)
                } else if episodes.isEmpty {
                    note("No saved episodes yet.")
                } else if episodes.count == limit {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .onAppear { limit += Self.page }
                }
            }
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 260 } action: { _, now in
            withAnimation(.easeInOut(duration: 0.15)) { passed = now }
        }
        .navigationTitle(passed ? show.title : "")
        .inlineTitle()
        .task(id: Wanted(saved: saved, limit: limit, saving: saving)) {
            await load()
            while saving || (cover == nil && looks < Self.coverLooks), !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                looks += 1
                guard !Task.isCancelled else { return }
                await load()
            }
        }
        .onChange(of: music.kept) { Task { await load() } }
        .refreshable { await load() }
        .alert(refused?.title ?? "", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } }), presenting: refused) { _ in
            Button("OK") {}
        } message: { refused in
            Text(refused.reason)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            AlbumCover(path: cover, connection: connection, glyph: 64, symbol: "mic")
                .frame(width: 200, height: 200)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            Text(show.title).font(.title2.bold())
            if let author = show.author {
                Text(author).font(.subheadline.weight(.semibold))
            }
            if let about {
                Text(about).font(.subheadline).foregroundStyle(.secondary).lineLimit(6)
            }
            if let trouble {
                Text("xixo could not check this show for new episodes. \(trouble)").font(.footnote).foregroundStyle(.red)
            }
            HStack(spacing: 8) {
                Choice(name: "All episodes", on: !saved) { saved = false }
                Choice(name: "Saved", on: saved) { saved = true }
                Spacer()
                if loaded {
                    Button(following ? "Stop following" : "Follow") { Task { await change() } }
                        .font(.subheadline.weight(.semibold))
                        .disabled(changing)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func note(_ said: String) -> some View {
        Text(said).font(.footnote).foregroundStyle(.secondary).padding(16)
    }

    private func row(_ episode: Episode) -> some View {
        let line = [episode.publishedAt?.formatted(date: .abbreviated, time: .omitted), episode.listened]
            .compactMap { $0 }.joined(separator: " · ")

        return HStack(alignment: .top, spacing: 12) {
            key(episode)
            NavigationLink(value: EpisodePage(episode: episode, show: shown)) { VStack(alignment: .leading, spacing: 3) {
                Text(episode.title).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                HStack(spacing: 4) {
                    if Shelf.shared.holds(episode.id) { Image(systemName: "arrow.down.circle.fill").accessibilityLabel("Downloaded") }
                    Text(line)
                }
                .font(.footnote).foregroundStyle(.secondary)
                if episode.standing == .failed {
                    Text("This episode was not saved. \(episode.error ?? "")").font(.footnote).foregroundStyle(.red)
                }
                if let description = episode.description {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            saver(episode)
        }
        .contextMenu {
            EpisodeActions(episode: episode, connection: connection, changed: load) { refused = Refused(title: "That did not work", reason: $0) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func key(_ episode: Episode) -> some View {
        let track = Music.Track(episode, of: show, art: cover)
        let here = music.track?.id == track.id

        return round(here && music.playing ? "pause.fill" : "play.fill",
              "\(here && music.playing ? "Pause" : "Play") \(episode.title)") {
            if here, music.failure == nil {
                music.toggle()
            } else {
                Task { await music.play([track], at: 0, connection: connection) }
            }
        }
    }

    @ViewBuilder
    private func saver(_ episode: Episode) -> some View {
        switch episode.standing {
        case .saved:
            EmptyView()
        case .saving:
            ProgressView().frame(width: 44, height: 44).accessibilityLabel("Saving")
        case .listed, .failed:
            Button { Task { await save(episode) } } label: {
                Image(systemName: episode.standing == .failed ? "arrow.clockwise" : "arrow.down.to.line")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(episode.standing == .failed ? "Try again to save" : "Save") \(episode.title)")
        }
    }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.quaternary, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save(_ episode: Episode) async {
        do {
            _ = try await connection.run(Operations.saveEpisode, .init(id: episode.id))
            await load()
        } catch {
            refused = Refused(title: "That episode could not be saved", reason: error.localizedDescription)
        }
    }

    private func change() async {
        let stopping = following
        changing = true
        defer { changing = false }
        do {
            if stopping {
                let kept = try await connection.run(Operations.unfollowPodcast, .init(id: show.id)).unfollowPodcast.podcast
                guard kept != nil else {
                    dismiss()
                    return
                }
            } else {
                _ = try await connection.run(Operations.followPodcast, .init(id: show.id))
            }
            await load()
        } catch {
            refused = Refused(title: stopping ? "xixo could not stop following that show" : "That show could not be followed", reason: error.localizedDescription)
        }
    }

    private func load() async {
        let (filter, most) = (saved, limit)
        do {
            let held = try await connection.run(Operations.episodes, .init(id: show.id, saved: filter, limit: most)).podcast
            guard !Task.isCancelled, filter == saved, most == limit else { return }
            episodes = held?.episodes ?? []
            about = held?.description
            art = held?.artUrl
            trouble = held?.error
            following = held?.following ?? false
            failure = held == nil ? "This show is not here." : nil
        } catch {
            guard !Task.isCancelled, filter == saved, most == limit else { return }
            failure = error.localizedDescription
        }
        loaded = true
    }
}
