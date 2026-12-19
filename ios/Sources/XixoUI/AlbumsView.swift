import SwiftUI
import XixoKit

struct AlbumsView: View {
    let albums: [Album]?
    var failure: String?
    var query = ""
    let connection: Connection
    let reload: () async -> Void

    @State private var songs: [Song] = []
    private let music = Music.shared
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    private var said: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shown: [Album] {
        let albums = albums ?? []
        let words = said.lowercased().split(separator: " ")
        guard !words.isEmpty else { return albums }

        return albums.filter { album in
            let held = "\(album.title) \(album.artist ?? "")".lowercased()
            return words.allSatisfy { held.contains($0) }
        }
    }

    var body: some View {
        ScrollView {
            if !said.isEmpty, !songs.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Songs")
                    ForEach(songs) { song in
                        found(song)
                    }
                    if !shown.isEmpty { heading("Albums").padding(.top, 12) }
                }
            }
            grid
        }
        .overlay {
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
            } else if !said.isEmpty, songs.isEmpty, shown.isEmpty { ContentUnavailableView.search(text: said) }
        }
        .task(id: said) {
            guard !said.isEmpty else {
                songs = []
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            if let held = try? await connection.run(Operations.songs, .init(query: said)).tracks { songs = held }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }

    private func found(_ song: Song) -> some View {
        let track = Music.Track(song)

        return Button {
            Task { await listen(to: song) }
        } label: {
            HStack(spacing: 12) {
                AlbumCover(path: song.feed.thumbnailUrl, connection: connection, corner: 4, glyph: 18)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .fontWeight(music.track?.id == track?.id && track != nil ? .semibold : .regular)
                        .lineLimit(1)
                    Text([song.artist, song.album].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(track == nil)
        .opacity(track == nil ? 0.4 : 1)
    }

    private func listen(to song: Song) async {
        guard let chosen = Music.Track(song) else { return }

        if let key = song.albumKey,
           let album = try? await connection.run(Operations.album, .init(key: key)).album {
            let tracks = album.tracks.compactMap { Music.Track($0, art: album.artUrl) }
            if let place = tracks.firstIndex(where: { $0.id == chosen.id }) {
                await music.play(tracks, at: place, connection: connection)
                return
            }
        }

        await music.play([chosen], at: 0, connection: connection)
    }

    private var grid: some View {
        Group {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(shown) { album in
                    NavigationLink(value: album) {
                        VStack(alignment: .leading, spacing: 6) {
                            AlbumCover(path: album.art, connection: connection)
                            Text(album.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(album.byline)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel([album.title, album.artist].compactMap { $0 }.joined(separator: ", "))
                }
            }
            .padding(16)
        }
    }
}

struct AlbumCover: View {
    let path: String?
    let connection: Connection
    var corner: CGFloat = 6
    var glyph: CGFloat = 40
    var symbol = "music.note"

    @State private var image: Image?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill().allowsHitTesting(false)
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
    let album: Album
    let connection: Connection

    @State private var songs: [Song] = []
    @State private var failure: String?
    @State private var loaded = false
    @State private var tone: Tone?
    @State private var passed = false
    private let music = Music.shared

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
            }
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 300 } action: { _, now in
            withAnimation(.easeInOut(duration: 0.15)) { passed = now }
        }
        .navigationTitle(passed ? album.title : "")
        .inlineTitle()
        .task { await load() }
        .task {
            guard let art = album.art, let data = try? await Images.shared.data(at: art, from: connection) else { return }
            let found = await Task.detached { Tone(data) }.value
            withAnimation(.easeOut(duration: 0.3)) { tone = found }
        }
        .refreshable { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            AlbumCover(path: album.art, connection: connection, glyph: 64)
                .frame(width: 240, height: 240)
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 20)

            Text(album.title).font(.title2.bold())
            if let artist = album.artist {
                Text(artist).font(.subheadline.weight(.semibold)).padding(.top, 6)
            }
            Text(["Album", album.year.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            HStack(spacing: 12) {
                Text(songs.isEmpty ? " " : length)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                ToggleGlyph(symbol: "shuffle", on: music.shuffled, label: "Shuffle") { music.shuffle() }
                PlayButton(playing: here && music.playing, loading: here && music.loading, size: 54, glyph: Self.paper) {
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
        }
        .padding(.horizontal, 16)
        .background {
            if let tone {
                LinearGradient(colors: [Color(tone).opacity(0.6), Color(tone).opacity(0)], startPoint: .top, endPoint: .bottom)
                    .overlay(alignment: .top) {
                        Color(tone).opacity(0.6).frame(height: 800).offset(y: -800)
                    }
            }
        }
    }

    private static var paper: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    private func note(_ said: String) -> some View {
        Text(said).font(.footnote).foregroundStyle(.secondary).padding(16)
    }

    private func row(_ song: Song) -> some View {
        let track = Music.Track(song, art: album.artUrl)
        let on = track != nil && music.track?.id == track?.id

        return Button {
            guard let track, let place = tracks.firstIndex(of: track) else { return }
            Task { await music.play(tracks, at: place, connection: connection) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .fontWeight(on ? .bold : .regular)
                        .lineLimit(1)
                    if let artist = song.artist ?? album.artist {
                        Text(artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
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
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(track == nil)
        .opacity(track == nil ? 0.4 : 1)
    }

    private func load() async {
        do {
            songs = try await connection.run(Operations.album, .init(key: album.key)).album?.tracks ?? []
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        loaded = true
    }
}
