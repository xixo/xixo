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
    @State private var opening: String?

    private var item: Shown { told ?? asked }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    VideoPoster(path: item.poster, symbol: item.movie ? "film" : "tv", connection: connection, corner: 12)
                        .frame(width: 180)
                    Text(item.title)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                    if !item.details.isEmpty {
                        Text(item.details)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    if let first = item.episodes?.first {
                        Button { Task { await play(first.feed.id) } } label: {
                            Label(item.movie ? "Play" : "Play S\(first.season ?? 1) E\(first.episode ?? 1)", systemImage: "play.fill")
                                .font(.headline)
                                .padding(.horizontal, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .disabled(opening != nil)
                        .contextMenu { NavigationLink(value: first.feed.id) { Label("Show file", systemImage: "doc") } }
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if let summary = item.summary {
                Section { Text(summary) }
            }

            if let directors = item.directors, !directors.isEmpty {
                Section("Directed by") { Text(directors.joined(separator: ", ")) }
            }

            if let cast = item.cast, !cast.isEmpty {
                Section("Cast") {
                    ForEach(cast, id: \.self) { person in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name)
                            if let part = person.as {
                                Text(part).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !item.movie {
                ForEach(item.seasons) { season in
                    Section(season.name) {
                        ForEach(season.episodes) { episode in
                            Button { Task { await play(episode.feed.id) } } label: {
                                HStack(spacing: 12) {
                                    Text(episode.episode.map(String.init) ?? "")
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(minWidth: 24, alignment: .trailing)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(episode.named).lineLimit(1)
                                        if !episode.said.isEmpty {
                                            Text(episode.said).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                    if opening == episode.feed.id {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "play.fill").font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(opening != nil)
                            .contextMenu { NavigationLink(value: episode.feed.id) { Label("Show file", systemImage: "doc") } }
                        }
                    }
                }
            }

            if item.found {
                Section {
                    Text(item.credit)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let failure {
                Section { Text(failure).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(item.title)
        .inlineTitle()
        .task { await load() }
        .refreshable { await load() }
        .player($playing, titled: item.title, connection: connection)
    }

    private func play(_ id: String) async {
        opening = id
        defer { opening = nil }
        failure = nil

        do {
            guard let media = try await connection.run(Operations.feed, .init(id: id)).feed?.media, !media.gone else {
                failure = "xixo no longer has this file."
                return
            }

            Music.shared.pause()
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
    }
}
