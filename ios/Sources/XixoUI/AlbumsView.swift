import SwiftUI
import XixoKit

struct AlbumsView: View {
    let albums: [Album]
    let connection: Connection

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(albums) { album in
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
                    image.resizable().scaledToFill()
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
