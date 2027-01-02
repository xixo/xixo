import SwiftUI
import XixoKit

enum MusicPage: Hashable, Identifiable {
    case album(Album)
    case artist(Artist)
    case show(Podcast)

    var id: String {
        switch self {
        case .album(let album): "album:\(album.key)"
        case .artist(let artist): "artist:\(artist.id)"
        case .show(let show): "show:\(show.id)"
        }
    }
}

extension Music.Track {
    var source: MusicPage? {
        if let show { return .show(show) }
        guard let albumKey, let album else { return nil }
        return .album(Album(key: albumKey, title: album, artist: artist, artUrl: thumbnail))
    }

    var maker: MusicPage? {
        if let show { return .show(show) }
        return artist.map { .artist(Artist(name: $0)) }
    }
}

struct MusicPageView: View {
    let page: MusicPage
    let connection: Connection

    var body: some View {
        Group {
            switch page {
            case .album(let album): AlbumView(album: album, connection: connection)
            case .artist(let artist): ArtistView(artist: artist, connection: connection)
            case .show(let show): PodcastView(show: show, connection: connection)
            }
        }
        .playerBar(on: page.id)
    }
}

struct ArtistRow: View {
    let artist: Artist
    let connection: Connection

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: artist) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(artist.name).fontWeight(.medium).lineLimit(1)
                        Text(artist.said).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                ForEach(artist.albums.prefix(4)) { album in
                    NavigationLink(value: album) {
                        AlbumCover(album: album, connection: connection, corner: 4).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { QueueActions(album, connection: connection) }
                    .accessibilityLabel(album.title)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

struct SongRow: View {
    let title: String
    let under: String?
    let on: Bool
    let gone: Bool
    var cover: String?
    var connection: Connection?
    let play: () -> Void

    private let music = Music.shared

    var body: some View {
        Button(action: play) {
            HStack(spacing: 12) {
                if let connection {
                    AlbumCover(path: cover, connection: connection, corner: 4, glyph: 18).frame(width: 48, height: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(on ? .bold : .regular).lineLimit(1)
                    if let under, !under.isEmpty {
                        Text(under).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if on {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: music.playing)
                        .accessibilityLabel(music.playing ? "Playing" : "Paused")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, connection == nil ? 9 : 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(gone)
        .opacity(gone ? 0.4 : 1)
    }
}

struct QueueActions: View {
    let connection: Connection
    let tracks: () async -> [Music.Track]

    init(connection: Connection, tracks: @escaping () async -> [Music.Track]) {
        self.connection = connection
        self.tracks = tracks
    }

    init(_ track: Music.Track?, connection: Connection) {
        self.init(connection: connection) { [track].compactMap { $0 } }
    }

    init(_ album: Album, connection: Connection) {
        self.init(connection: connection) {
            guard let found = try? await connection.run(Operations.album, .init(key: album.key)).album else { return [] }
            return MusicLibrary.once(found.tracks).compactMap { Music.Track($0, art: found.artUrl) }
        }
    }

    var body: some View {
        Button { add(next: true) } label: { Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") }
        Button { add(next: false) } label: { Label("Add to queue", systemImage: "text.line.last.and.arrowtriangle.forward") }
    }

    private func add(next: Bool) {
        Task { await Music.shared.line(await tracks(), next: next, connection: connection) }
    }
}

extension Music {
    func listen(to song: Song, connection: Connection) async {
        guard let chosen = Track(song) else { return }

        if let key = song.albumKey,
           let album = try? await connection.run(Operations.album, .init(key: key)).album {
            let tracks = MusicLibrary.once(album.tracks, keeping: song.id).compactMap { Track($0, art: album.artUrl) }
            if let place = tracks.firstIndex(where: { $0.id == chosen.id }) {
                await play(tracks, at: place, connection: connection)
                return
            }
        }

        await play([chosen], at: 0, connection: connection)
    }
}

struct ArtistView: View {
    let artist: Artist
    let connection: Connection

    @Environment(\.albums) private var library
    @State private var albums: [Album] = []
    @State private var songs: [Song] = []
    @State private var tracks: [Music.Track] = []
    @State private var failure: String?
    @State private var loaded = false
    @State private var gathering = false
    @State private var everySong = false
    @State private var tone: Tone?
    @State private var passed = false

    private static let few = 5
    private let music = Music.shared

    private var name: String { albums.first?.artist ?? artist.name }
    private var shown: [Song] { everySong ? songs : Array(songs.prefix(Self.few)) }
    private var here: Bool { !tracks.isEmpty && music.holds(tracks) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header

                if !albums.isEmpty {
                    heading("Albums")
                    ForEach(albums) { album in
                        NavigationLink(value: album) { row(album) }.buttonStyle(.plain)
                    }
                }

                if !songs.isEmpty {
                    heading("Songs")
                    ForEach(shown) { song in
                        let track = Music.Track(song)
                        SongRow(title: song.title, under: song.album, on: track != nil && music.track?.id == track?.id,
                                gone: track == nil, cover: art(of: song), connection: connection) {
                            Task { await music.listen(to: song, connection: connection) }
                        }
                        .contextMenu { QueueActions(track, connection: connection) }
                    }
                    if songs.count > Self.few {
                        Button(everySong ? "Show fewer songs" : "Show more songs") {
                            withAnimation(.easeInOut(duration: 0.2)) { everySong.toggle() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }

                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.secondary).padding(16)
                } else if loaded, albums.isEmpty, songs.isEmpty {
                    Text("xixo has no music by this artist.").font(.footnote).foregroundStyle(.secondary).padding(16)
                } else if !loaded, albums.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(32)
                }
            }
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 260 } action: { _, now in
            withAnimation(.easeInOut(duration: 0.15)) { passed = now }
        }
        .navigationTitle(passed ? name : "")
        .inlineTitle()
        .task {
            albums = artist.albums.isEmpty ? MusicLibrary.albums(of: artist.name, in: library) : artist.albums
            await load()
        }
        .task(id: albums.first?.art) {
            guard let art = albums.first?.art, let data = try? await Images.shared.data(at: art, from: connection) else { return }
            let found = await Task.detached { Tone(data) }.value
            withAnimation(.easeOut(duration: 0.3)) { tone = found }
        }
        .refreshable { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            AlbumCover(artist: Artist(name: artist.name, albums: albums), connection: connection, corner: 100)
                .frame(width: 200, height: 200)
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 20)

            Text(name).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.7)

            HStack(spacing: 12) {
                Text(albums.isEmpty ? " " : Artist(name: name, albums: albums).said)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                ToggleGlyph(symbol: "shuffle", on: music.shuffled, label: "Shuffle") { music.shuffle() }
                PlayButton(playing: here && music.playing, loading: gathering || here && music.loading, size: 54, glyph: .paper) {
                    Task { await playAll() }
                }
                .disabled(gathering || albums.isEmpty && songs.isEmpty)
                .opacity(albums.isEmpty && songs.isEmpty ? 0.4 : 1)
            }
            .padding(.top, 8)
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 16)
        .background { ToneWash(tone: tone) }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.title3.bold()).padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ album: Album) -> some View {
        HStack(spacing: 14) {
            AlbumCover(album: album, connection: connection).frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 3) {
                Text(album.title).fontWeight(.medium).lineLimit(2)
                Text(["Album", album.year.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func art(of song: Song) -> String? {
        albums.first { $0.key == song.albumKey }?.art ?? song.feed.thumbnailUrl
    }

    private func load() async {
        do {
            async let every = connection.run(Operations.albums, Empty()).albums
            async let found = connection.run(Operations.songs, .init(query: artist.name)).tracks
            albums = MusicLibrary.albums(of: artist.name, in: try await every)
            songs = MusicLibrary.once(MusicLibrary.songs(of: artist.name, in: try await found))
            failure = nil
        } catch where error.isCancellation {
            return
        } catch {
            failure = error.localizedDescription
        }
        loaded = true
    }

    private func playAll() async {
        if here, music.failure == nil {
            music.toggle()
            return
        }
        gathering = true
        defer { gathering = false }
        var held: [Music.Track] = []
        for album in albums {
            guard let found = try? await connection.run(Operations.album, .init(key: album.key)).album else { continue }
            held += MusicLibrary.once(found.tracks).compactMap { Music.Track($0, art: found.artUrl) }
        }
        if held.isEmpty { held = songs.compactMap { Music.Track($0) } }
        guard !Task.isCancelled else { return }
        tracks = held
        await music.play(held, at: nil, connection: connection)
    }
}

extension EnvironmentValues {
    @Entry var albums: [Album] = []
}

extension Color {
    static var paper: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }
}

struct Choice: View {
    let name: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? .primary : .secondary)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background { if on { Capsule().fill(.quaternary) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct CoverHeader<Cover: View, Byline: View, Actions: View>: View {
    let title: String
    let detail: String
    let tone: Tone?
    @ViewBuilder let cover: Cover
    @ViewBuilder let byline: Byline
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cover
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                        byline
                        if !detail.isEmpty {
                            Text(detail).font(.subheadline.weight(.medium)).opacity(0.85)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                            .padding(.top, -48)
                            .allowsHitTesting(false)
                    }
                }
                .clipped()

            HStack(spacing: 12) { actions }
                .padding(.top, 8)
                .padding(.bottom, 10)
                .padding(.horizontal, 16)
        }
        .background { ToneWash(tone: tone) }
    }
}

struct ToneWash: View {
    let tone: Tone?

    var body: some View {
        if let tone {
            LinearGradient(colors: [Color(tone).opacity(0.6), Color(tone).opacity(0)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .top) {
                    Color(tone).opacity(0.6).frame(height: 800).offset(y: -800)
                }
        }
    }
}

struct LetterRail: View {
    let letters: [String]
    let jump: (String) -> Void

    @State private var held: String?
    @State private var spoken = 0
    private let line: CGFloat = 15

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(short(letter))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(held == letter ? .primary : .secondary)
                    .frame(width: 28, height: line)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { touch in choose(at: Int((touch.location.y - 8) / line)) }
            .onEnded { _ in held = nil })
        .overlay(alignment: .topTrailing) {
            if let held, let place = letters.firstIndex(of: held) {
                Text(short(held))
                    .font(.title.bold())
                    .frame(minWidth: 56, minHeight: 56)
                    .padding(.horizontal, 4)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .fixedSize()
                    .offset(x: -40, y: 8 + line * (CGFloat(place) + 0.5) - 28)
                    .allowsHitTesting(false)
            }
        }
        .sensoryFeedback(.selection, trigger: held) { _, now in now != nil }
        .accessibilityElement()
        .accessibilityLabel("Jump to")
        .accessibilityValue(letters.indices.contains(spoken) ? letters[spoken] : "")
        .accessibilityAdjustableAction { way in
            let next = min(max(spoken + (way == .increment ? 1 : -1), 0), letters.count - 1)
            guard letters.indices.contains(next), next != spoken else { return }
            spoken = next
            jump(letters[next])
        }
    }

    private func short(_ letter: String) -> String {
        letter.count == 4 ? "’" + letter.suffix(2) : letter
    }

    private func choose(at place: Int) {
        guard let letter = letters.indices.contains(place) ? letters[place] : place < 0 ? letters.first : letters.last,
              letter != held else { return }
        held = letter
        jump(letter)
    }
}
