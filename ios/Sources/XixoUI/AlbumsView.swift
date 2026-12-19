import SwiftUI
import XixoKit

struct AlbumsView: View {
    let albums: [Album]
    var query = ""
    let connection: Connection

    @State private var songs: [Song] = []
    private let music = Music.shared
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    private var said: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shown: [Album] {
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
                        Divider().padding(.leading, 16)
                    }
                    if !shown.isEmpty { heading("Albums").padding(.top, 12) }
                }
            }
            grid
        }
        .overlay {
            if !said.isEmpty, songs.isEmpty, shown.isEmpty { ContentUnavailableView.search(text: said) }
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
                Text(Song.clock(song.seconds))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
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
                        Image(systemName: "music.note")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.quaternary, lineWidth: 0.5))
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
    private let music = Music.shared

    private var tracks: [Music.Track] { songs.compactMap { Music.Track($0, art: album.artUrl) } }
    private var discs: Bool { Set(songs.map { $0.disc ?? 1 }).count > 1 }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    AlbumCover(path: album.art, connection: connection)
                        .frame(maxWidth: 240)
                    Text(album.title)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    if !album.byline.isEmpty {
                        Text(album.byline)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        Task { await music.play(tracks, at: 0, connection: connection) }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: 200)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.primary)
                    .disabled(tracks.isEmpty)
                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)
            }

            Section {
                ForEach(songs) { song in
                    row(song)
                }
            } footer: {
                if let failure {
                    Text(failure)
                } else if loaded, songs.isEmpty {
                    Text("This album has no tracks you can play.")
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(album.title)
        .inlineTitle()
        .overlay { if !loaded { ProgressView() } }
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ song: Song) -> some View {
        let track = Music.Track(song, art: album.artUrl)
        let on = track != nil && music.track?.id == track?.id

        return Button {
            guard let track, let place = tracks.firstIndex(of: track) else { return }
            Task { await music.play(tracks, at: place, connection: connection) }
        } label: {
            HStack(spacing: 12) {
                Group {
                    if on {
                        Image(systemName: music.playing ? "speaker.wave.2.fill" : "speaker.fill")
                    } else {
                        Text(place(of: song))
                    }
                }
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .fontWeight(on ? .semibold : .regular)
                        .lineLimit(1)
                    if let artist = song.artist, artist != album.artist {
                        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text(Song.clock(song.seconds))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(track == nil)
        .opacity(track == nil ? 0.4 : 1)
    }

    private func place(of song: Song) -> String {
        guard let number = song.number else { return "" }

        return discs ? "\(song.disc ?? 1)-\(number)" : "\(number)"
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
