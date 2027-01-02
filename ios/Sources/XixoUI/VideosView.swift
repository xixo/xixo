import SwiftUI
import XixoKit

struct VideosView: View {
    var query = ""
    let connection: Connection
    var counted: (Int) -> Void = { _ in }

    @AppStorage("videosShowTV") private var tv = false
    @State private var listed: [String: [Shown]] = [:]
    @State private var failure: String?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 14, alignment: .top)]

    private var kind: String { tv ? "episode" : "movie" }
    private var said: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var held: [Shown]? { listed[kind] }
    private var shown: [Shown] { (held ?? []).filter { said.isEmpty || $0.matches(said) } }

    var body: some View {
        ScrollView {
            HStack(spacing: 8) {
                Choice(name: "Movies", on: !tv) { tv = false }
                Choice(name: "TV shows", on: tv) { tv = true }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(shown) { item in
                    NavigationLink(value: item) { PosterTile(item: item, connection: connection) }
                        .buttonStyle(.plain)
                        .accessibilityLabel([item.title, item.byline].filter { !$0.isEmpty }.joined(separator: ", "))
                }
            }
            .padding(16)
        }
        .overlay { empty }
        .task(id: kind) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        failure = nil
        do {
            listed[kind] = try await connection.run(Operations.shows, .init(kind: kind)).shows
            counted(listed.values.reduce(0) { $0 + $1.count })
        } catch where error.isCancellation {
        } catch {
            failure = error.localizedDescription
        }
    }

    @ViewBuilder
    private var empty: some View {
        if held == nil, let failure {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else if held == nil {
            ProgressView()
        } else if held?.isEmpty == true, said.isEmpty {
            ContentUnavailableView(tv ? "No TV shows yet" : "No movies yet", systemImage: tv ? "tv" : "film",
                                   description: Text(tv
                                       ? "A video named with its show and episode, such as The Office S02E03, shows up here."
                                       : "A video named with its title and year, such as Inception (2010), shows up here."))
        } else if shown.isEmpty, !said.isEmpty {
            ContentUnavailableView.search(text: said)
        }
    }
}

struct PosterTile: View {
    let item: Shown
    let connection: Connection

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VideoPoster(path: item.poster, symbol: item.movie ? "film" : "tv", connection: connection)
            Text(item.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(item.byline)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

struct VideoPoster: View {
    let path: String?
    var symbol = "film"
    let connection: Connection
    var corner: CGFloat = 8

    @State private var image: Image?

    var body: some View {
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill().allowsHitTesting(false)
                } else {
                    ZStack {
                        Rectangle().fill(.quaternary)
                        Image(systemName: symbol)
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(.quaternary, lineWidth: 0.5))
            .task(id: path) { image = await Remote.image(path, connection) }
            .accessibilityHidden(true)
    }
}

struct ShownView: View {
    let asked: Shown
    let connection: Connection

    @State private var told: Shown?
    @State private var failure: String?
    @State private var playing: Media?
    @State private var watching: String?
    @State private var opening: String?
    @State private var watches: [String: Watch] = [:]
    @State private var tone: Tone?
    @State private var passed = false
    @State private var whole = false
    @State private var enlarged = false
    @State private var frames: [Frame] = []
    @State private var starting: Double?

    private var item: Shown { told ?? asked }
    private var next: Shown.Episode? { Watch.next(of: item.episodes ?? [], given: watches) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header

                if let summary = item.summary {
                    Text(summary)
                        .font(.body)
                        .lineLimit(whole ? nil : 4)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { whole.toggle() } }
                        .accessibilityHint(whole ? "Shows less" : "Shows all of it")
                }

                if !item.movie {
                    ForEach(item.seasons) { season in
                        heading(season.name)
                        ForEach(season.episodes) { row($0) }
                    }
                }

                if let cast = item.cast, !cast.isEmpty {
                    heading("Cast")
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(cast, id: \.self) { person in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(person.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(person.as ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(width: 150, alignment: .leading)
                                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if !item.information.isEmpty {
                    heading("Information")
                    VStack(spacing: 0) {
                        ForEach(item.information) { fact in
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                Text(fact.name).foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                                Text(fact.value).multilineTextAlignment(.trailing)
                            }
                            .font(.subheadline)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .accessibilityElement(children: .combine)
                            if fact.id != item.information.last?.id { Divider().padding(.leading, 14) }
                        }
                    }
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
                }

                if let failure { note(failure) }
            }
            .padding(.bottom, 24)
        }
        .background(alignment: .top) { ToneWash(tone: tone).frame(height: 420).ignoresSafeArea(.container, edges: .top) }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 290 } action: { _, now in
            withAnimation(.easeInOut(duration: 0.15)) { passed = now }
        }
        .navigationTitle(passed ? item.title : "")
        .inlineTitle()
        .task { await load() }
        .task(id: item.poster) {
            guard let poster = item.poster, let data = try? await Images.shared.data(at: poster, from: connection) else { return }
            let found = await Task.detached { Tone(data) }.value
            withAnimation(.easeOut(duration: 0.3)) { tone = found }
        }
        .onChange(of: playing) { _, now in
            if now == nil { Task { await remember() } }
        }
        .refreshable { await load() }
        .player($playing, titled: item.title, feed: watching, from: starting, connection: connection)
        #if os(iOS)
        .fullScreenCover(isPresented: $enlarged) { PosterView(path: item.poster, connection: connection) }
        #else
        .sheet(isPresented: $enlarged) { PosterView(path: item.poster, connection: connection).frame(minWidth: 480, minHeight: 720) }
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    VideoPoster(path: item.poster, symbol: item.movie ? "film" : "tv", connection: connection, corner: 12)
                        .onTapGesture { if item.poster != nil { enlarged = true } }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel("Poster")
                        .accessibilityHint("Shows it full screen")

                    if let next {
                        ForEach(frames) { frame in
                            Button { Task { await play(next.feed.id, from: frame.seconds) } } label: {
                                FrameTile(frame: frame, connection: connection)
                            }
                            .buttonStyle(.plain)
                            .disabled(opening != nil)
                            .accessibilityLabel("Play from \(frame.clock)")
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 250)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                if !item.facts.isEmpty {
                    Text(item.facts).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            HStack(spacing: 12) {
                if let next { upNext(next) }
                Spacer()
                if let next {
                    Menu {
                        NavigationLink(value: next.feed.id) { Label("Show file", systemImage: "doc") }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("More")
                    PlayButton(playing: false, loading: opening == next.feed.id, size: 54, glyph: .paper) {
                        Task { await play(next.feed.id) }
                    }
                    .disabled(opening != nil)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 10)
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private func upNext(_ episode: Shown.Episode) -> some View {
        let held = watches[episode.feed.id]
        let named = item.movie ? nil : "S\(episode.season ?? 1) E\(episode.episode ?? 1)"
        let said = [named, held?.left].compactMap { $0 }.joined(separator: " · ")

        if !said.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(said).font(.subheadline.weight(.semibold))
                if let held, held.started { Watched(share: held.share).frame(width: 160) }
            }
        }
    }

    private func heading(_ said: String) -> some View {
        Text(said)
            .font(.title3.bold())
            .padding(.horizontal, 16)
            .padding(.top, 28)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ said: String) -> some View {
        Text(said).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.top, 20)
    }

    private func row(_ episode: Shown.Episode) -> some View {
        let held = watches[episode.feed.id]

        return Button { Task { await play(episode.feed.id) } } label: {
            HStack(spacing: 12) {
                Text(episode.episode.map(String.init) ?? "")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 24, alignment: .trailing)
                VStack(alignment: .leading, spacing: 3) {
                    Text(episode.named).lineLimit(1)
                    let under = [held?.left, episode.said].compactMap { $0 }.filter { !$0.isEmpty }.first
                    if let under {
                        Text(under).font(.caption).foregroundStyle(.secondary)
                    }
                    if let held, held.started { Watched(share: held.share).padding(.top, 2) }
                }
                Spacer(minLength: 8)
                if opening == episode.feed.id {
                    ProgressView()
                } else if held?.finished == true {
                    Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityLabel("Watched")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(opening != nil)
        .contextMenu { NavigationLink(value: episode.feed.id) { Label("Show file", systemImage: "doc") } }
    }

    private func play(_ id: String, from: Double? = nil) async {
        opening = id
        defer { opening = nil }
        failure = nil

        do {
            guard let media = try await connection.run(Operations.feed, .init(id: id)).feed?.media, !media.gone else {
                failure = "xixo no longer has this file."
                return
            }

            Music.shared.pause()
            watching = id
            starting = from
            playing = media
        } catch where error.isCancellation {
        } catch {
            failure = error.localizedDescription
        }
    }

    private func load() async {
        failure = nil
        do {
            told = try await connection.run(Operations.shown, .init(key: asked.key)).shown
        } catch where error.isCancellation {
        } catch {
            failure = error.localizedDescription
        }
        await remember()
        await frame()
    }

    private func frame() async {
        guard let id = next?.feed.id, let held = try? await connection.run(Operations.frames, .init(id: id)) else { return }

        frames = held.frames
    }

    private func remember() async {
        let ids = (item.episodes ?? []).map(\.feed.id)
        guard !ids.isEmpty, let held = try? await connection.run(Operations.watches, .init(feedIds: Array(ids.prefix(200)))).watches else { return }

        watches = Dictionary(held.map { ($0.feedId, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

struct FrameTile: View {
    let frame: Frame
    let connection: Connection

    @State private var image: Image?

    var body: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(frame.clock)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
            .task(id: frame.path) { image = await Remote.image(frame.path, connection) }
    }
}

struct Watched: View {
    let share: Double

    var body: some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: 3)
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule().fill(.primary).frame(width: space.size.width * min(max(share, 0), 1))
                }
            }
            .accessibilityHidden(true)
    }
}

struct PosterView: View {
    let path: String?
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?
    @State private var zoom = 1.0
    @State private var pulled = CGSize.zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea().opacity(1 - min(abs(pulled.height) / 600, 0.6))

            if let image {
                image
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoom)
                    .offset(pulled)
                    .gesture(MagnifyGesture().onChanged { zoom = min(max($0.magnification, 1), 4) }.onEnded { _ in
                        withAnimation(.spring(duration: 0.3)) { zoom = 1 }
                    })
                    .simultaneousGesture(DragGesture().onChanged { pulled = CGSize(width: 0, height: $0.translation.height) }.onEnded {
                        if abs($0.translation.height) > 140 {
                            dismiss()
                        } else {
                            withAnimation(.spring(duration: 0.3)) { pulled = .zero }
                        }
                    })
                    .accessibilityLabel("Poster")
            } else {
                ProgressView().tint(.white)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .accessibilityAction(.escape) { dismiss() }
        .task { image = await Remote.image(path, connection) }
        .preferredColorScheme(.dark)
        #if os(iOS)
        .statusBarHidden()
        .presentationBackground(.clear)
        #endif
    }
}
