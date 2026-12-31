import SwiftUI
import XixoKit

extension AlbumOrder {
    var name: String {
        switch self {
        case .artist: "Artist"
        case .title: "Title"
        case .newest: "Newest"
        case .oldest: "Oldest"
        }
    }
}

struct AlbumsView: View {
    let albums: [Album]?
    var failure: String?
    var query = ""
    let connection: Connection
    let reload: () async -> Void

    @AppStorage("musicByArtist") private var byArtist = false
    @AppStorage("musicOrder") private var order = AlbumOrder.artist
    @State private var songs: [Song] = []
    @State private var filter = ""
    @FocusState private var filtering: Bool

    private static let long = 24
    private let music = Music.shared
    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .top)]

    private var asked: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var said: String { asked.isEmpty ? filter.trimmingCharacters(in: .whitespacesAndNewlines) : asked }
    private var words: [Substring] { MusicLibrary.folded(said).lowercased().split(separator: " ") }

    private func matching(_ held: String) -> Bool {
        let plain = MusicLibrary.folded(held).lowercased()
        return words.allSatisfy { plain.contains($0) }
    }

    var body: some View {
        let letters = said.isEmpty ? shelves : []
        let railed = letters.count > 3

        return ScrollViewReader { page in
            ScrollView {
                if asked.isEmpty, albums?.isEmpty == false { finder }
                if said.isEmpty { browse.padding(.trailing, railed ? 14 : 0) } else { results }
            }
            .scrollDismissesKeyboard(.immediately)
            .overlay(alignment: .trailing) {
                if railed {
                    LetterRail(letters: letters.map(\.letter)) { letter in
                        guard let first = letters.first(where: { $0.letter == letter })?.first else { return }
                        page.scrollTo(first, anchor: .top)
                    }
                }
            }
        }
        .overlay { empty }
        .task(id: asked) {
            guard !asked.isEmpty else {
                songs = []
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            if let held = try? await connection.run(Operations.songs, .init(query: asked)).tracks { songs = MusicLibrary.once(held) }
        }
    }

    private var finder: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find an artist or album", text: $filter)
                .focused($filtering)
                .autocorrectionDisabled()
                .submitLabel(.done)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            if !filter.isEmpty {
                Button {
                    filter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var shelves: [(letter: String, first: String)] {
        guard let albums, albums.count >= Self.long else { return [] }
        if byArtist {
            let artists = MusicLibrary.artists(albums)
            guard artists.count >= Self.long else { return [] }
            return MusicLibrary.shelves(artists).compactMap { shelf in shelf.items.first.map { (shelf.id, $0.id) } }
        }
        return MusicLibrary.shelves(albums, by: order).compactMap { shelf in shelf.items.first.map { (shelf.id, $0.id) } }
    }

    @ViewBuilder
    private var browse: some View {
        if let albums, !albums.isEmpty {
            shelf("Recently played", MusicLibrary.played(albums))
            shelf("Recently added", MusicLibrary.added(albums))

            HStack(spacing: 8) {
                Choice(name: "Albums", on: !byArtist) { byArtist = false }
                Choice(name: "Artists", on: byArtist) { byArtist = true }
                Spacer()
                if !byArtist {
                    Menu {
                        Picker("Sort by", selection: $order) {
                            ForEach(AlbumOrder.allCases, id: \.self) { Text($0.name).tag($0) }
                        }
                    } label: {
                        Label(order.name, systemImage: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .frame(height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sort by \(order.name)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if byArtist {
                LazyVStack(spacing: 0) {
                    ForEach(MusicLibrary.artists(albums)) { ArtistRow(artist: $0, connection: connection) }
                }
                .padding(.vertical, 8)
            } else {
                grid(MusicLibrary.sorted(albums, by: order))
            }
        }
    }

    private var results: some View {
        let held = albums ?? []
        let artists = MusicLibrary.artists(held).filter { matching($0.name) }
        let covers = Dictionary(held.map { ($0.key, $0.art) }) { first, _ in first }.compactMapValues { $0 }
        let found = held.filter { matching("\($0.title) \($0.artist ?? "")") }

        return VStack(alignment: .leading, spacing: 0) {
            if !artists.isEmpty {
                heading("Artists")
                ForEach(artists.prefix(asked.isEmpty ? 12 : 5)) { ArtistRow(artist: $0, connection: connection) }
            }
            if !songs.isEmpty {
                heading("Songs")
                ForEach(songs) { song in
                    let track = Music.Track(song)
                    SongRow(title: song.title, under: [song.artist, song.album].compactMap { $0 }.joined(separator: " · "),
                            on: track != nil && music.track?.id == track?.id, gone: track == nil,
                            cover: covers[song.albumKey ?? ""] ?? song.feed.thumbnailUrl, connection: connection) {
                        Task { await music.listen(to: song, connection: connection) }
                    }
                    .contextMenu { QueueActions(track, connection: connection) }
                }
            }
            if !found.isEmpty {
                heading("Albums")
                grid(found)
            }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if albums == nil, let failure {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await reload() } }
            }
        } else if albums == nil {
            ProgressView()
        } else if albums?.isEmpty == true, said.isEmpty {
            ContentUnavailableView("No music yet", systemImage: "music.note",
                                   description: Text("Songs with an album or artist tag show up here."))
        } else if !said.isEmpty, songs.isEmpty, albums?.contains(where: { matching("\($0.title) \($0.artist ?? "")") }) != true {
            ContentUnavailableView.search(text: said)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func shelf(_ title: String, _ shown: [Album]) -> some View {
        if shown.count >= 3 {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.title3.bold()).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(shown) { album in
                            NavigationLink(value: album) { AlbumTile(album: album, connection: connection).frame(width: 132) }
                                .buttonStyle(.plain)
                                .contextMenu { QueueActions(album, connection: connection) }
                                .accessibilityLabel([album.title, album.artist].compactMap { $0 }.joined(separator: ", "))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
    }

    private func grid(_ shown: [Album]) -> some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(shown) { album in
                NavigationLink(value: album) { AlbumTile(album: album, connection: connection) }
                    .buttonStyle(.plain)
                    .contextMenu { QueueActions(album, connection: connection) }
                    .accessibilityLabel([album.title, album.artist].compactMap { $0 }.joined(separator: ", "))
            }
        }
        .padding(16)
    }
}

struct AlbumTile: View {
    let album: Album
    let connection: Connection
    var byline: String?

    private var lines: (first: String, second: String) {
        if album.artUrl != nil { return (album.title, byline ?? album.byline) }
        if let byline { return (byline, " ") }
        return (album.artist ?? album.title, album.year.map(String.init) ?? " ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AlbumCover(album: album, connection: connection)
            Text(lines.first)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(lines.second)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct DrawnCover: View {
    let drawn: AlbumCover.Drawn

    var body: some View {
        GeometryReader { space in
            let side = min(space.size.width, space.size.height)
            let hue = Double(drawn.seed) / 360

            ZStack(alignment: drawn.centered ? .center : .bottomLeading) {
                LinearGradient(colors: [Color(hue: hue, saturation: 0.42, brightness: 0.52),
                                        Color(hue: (hue + 0.09).truncatingRemainder(dividingBy: 1), saturation: 0.5, brightness: 0.28)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if side >= 44 {
                    Text(drawn.words)
                        .font(.system(size: drawn.centered ? side * 0.36 : max(11, side * 0.13), weight: .bold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(drawn.centered ? 1 : 4)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.leading)
                        .padding(drawn.centered ? 0 : side * 0.09)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
        }
    }
}

struct AlbumCover: View {
    let path: String?
    let connection: Connection
    var corner: CGFloat = 6
    var glyph: CGFloat = 40
    var symbol = "music.note"
    var drawn: Drawn?

    struct Drawn: Equatable {
        let words: String
        let seed: Int
        var centered = false
    }

    init(path: String?, connection: Connection, corner: CGFloat = 6, glyph: CGFloat = 40, symbol: String = "music.note", drawn: Drawn? = nil) {
        self.path = path
        self.connection = connection
        self.corner = corner
        self.glyph = glyph
        self.symbol = symbol
        self.drawn = drawn
    }

    init(album: Album, connection: Connection, corner: CGFloat = 6) {
        self.init(path: album.artUrl, connection: connection, corner: corner,
                  drawn: Drawn(words: album.title, seed: MusicLibrary.seed(album.key)))
    }

    init(artist: Artist, connection: Connection, corner: CGFloat = 28) {
        self.init(path: artist.albums.lazy.compactMap(\.artUrl).first, connection: connection, corner: corner,
                  drawn: Drawn(words: MusicLibrary.initials(artist.name), seed: MusicLibrary.seed(artist.id), centered: true))
    }

    @State private var image: Image?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill().allowsHitTesting(false)
                } else if let drawn {
                    DrawnCover(drawn: path == nil ? drawn : .init(words: "", seed: drawn.seed))
                } else {
                    ZStack {
                        Rectangle().fill(.quaternary)
                        Image(systemName: symbol)
                            .font(.system(size: glyph, weight: .light))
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

struct AlbumView: View {
    private let asked: Album
    private let connection: Connection

    @Environment(\.albums) private var library
    @State private var told: Album?
    @State private var more: [Album] = []

    @State private var songs: [Song] = []
    @State private var failure: String?
    @State private var loaded = false
    @State private var tone: Tone?
    @State private var passed = false
    private let music = Music.shared

    init(album: Album, connection: Connection) {
        asked = album
        self.connection = connection
    }

    private var album: Album { told ?? asked }
    private var tracks: [Music.Track] { songs.compactMap { Music.Track($0, art: album.artUrl) } }
    private var discs: [Int] { Set(songs.map { $0.disc ?? 1 }).sorted() }
    private var here: Bool { music.holds(tracks) }

    private var length: String {
        let minutes = Int((songs.compactMap(\.seconds).reduce(0, +) / 60).rounded())
        let count = songs.count == 1 ? "1 song" : "\(songs.count) songs"
        guard minutes > 0 else { return count }
        return count + " · " + (minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min")
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                ForEach(songs) { song in
                    if discs.count > 1, songs.first(where: { ($0.disc ?? 1) == (song.disc ?? 1) })?.id == song.id {
                        Text("Disc \(song.disc ?? 1)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            .padding(.bottom, 6)
                    }
                    row(song)
                }
                if let failure {
                    note(failure)
                } else if loaded, songs.isEmpty {
                    note("This album has no tracks you can play.")
                } else if !loaded {
                    ProgressView().frame(maxWidth: .infinity).padding(32)
                }
                if !more.isEmpty, let artist = album.artist { others(by: artist) }
            }
            .padding(.bottom, 24)
        }
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 300 } action: { _, now in
            withAnimation(.easeInOut(duration: 0.15)) { passed = now }
        }
        .navigationTitle(passed ? album.title : "")
        .inlineTitle()
        .task { await load() }
        .task(id: album.art) {
            guard let art = album.art, let data = try? await Images.shared.data(at: art, from: connection) else { return }
            let found = await Task.detached { Tone(data) }.value
            withAnimation(.easeOut(duration: 0.3)) { tone = found }
        }
        .refreshable { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            AlbumCover(path: album.artUrl, connection: connection, corner: 0,
                       drawn: .init(words: "", seed: MusicLibrary.seed(album.key)))
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.title).font(.title2.bold()).lineLimit(2)
                        if let artist = album.artist {
                            NavigationLink(value: Artist(name: artist)) {
                                Text(artist).font(.subheadline.weight(.semibold)).padding(.vertical, 4).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the artist")
                        }
                        Text([album.year.map(String.init), songs.isEmpty ? nil : length].compactMap { $0 }.joined(separator: " · "))
                            .font(.footnote)
                            .opacity(0.8)
                    }
                    .foregroundStyle(.white)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                            .padding(.top, -48)
                    }
                }
                .clipped()

            HStack(spacing: 12) {
                Spacer()
                Menu {
                    QueueActions(connection: connection) { tracks }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(tracks.isEmpty)
                .accessibilityLabel("More")
                ToggleGlyph(symbol: "shuffle", on: music.shuffled, label: "Shuffle") { music.shuffle() }
                PlayButton(playing: here && music.playing, loading: here && music.loading, size: 54, glyph: .paper) {
                    if here, music.failure == nil {
                        music.toggle()
                    } else {
                        Task { await music.play(tracks, at: nil, connection: connection) }
                    }
                }
                .disabled(tracks.isEmpty)
                .opacity(tracks.isEmpty ? 0.4 : 1)
            }
            .padding(.top, 8)
            .padding(.bottom, 10)
            .padding(.horizontal, 16)
        }
        .background { ToneWash(tone: tone) }
    }

    private func others(by artist: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("More by \(artist)").font(.title3.bold()).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(more) { other in
                        NavigationLink(value: other) {
                            AlbumTile(album: other, connection: connection, byline: other.year.map(String.init) ?? "Album").frame(width: 140)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { QueueActions(other, connection: connection) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 28)
    }

    private func note(_ said: String) -> some View {
        Text(said).font(.footnote).foregroundStyle(.secondary).padding(16)
    }

    private func row(_ song: Song) -> some View {
        let track = Music.Track(song, art: album.artUrl)
        let on = track != nil && music.track?.id == track?.id

        return SongRow(title: song.title, under: song.artist ?? album.artist, on: on, gone: track == nil) {
            guard let track, let place = tracks.firstIndex(of: track) else { return }
            Task { await music.play(tracks, at: place, connection: connection) }
        }
        .contextMenu { QueueActions(track, connection: connection) }
    }

    private func load() async {
        do {
            let held = try await connection.run(Operations.album, .init(key: asked.key)).album
            if let held { told = held.album }
            songs = MusicLibrary.once(held?.tracks ?? [])
            failure = nil
        } catch where error.isCancellation {
            return
        } catch {
            failure = error.localizedDescription
        }
        loaded = true
        guard let artist = album.artist else { return }
        let every = library.isEmpty ? try? await connection.run(Operations.albums, Empty()).albums : library
        more = MusicLibrary.albums(of: artist, in: every ?? []).filter { $0.key != asked.key }
    }
}
