import SwiftUI
import XixoKit

struct PodcastsView: View {
    let query: String
    let connection: Connection
    let counted: (Int) -> Void

    @State private var shows: [Podcast] = []
    @State private var loaded = false
    @State private var address = ""
    @State private var following = false
    @State private var failure: String?
    @State private var opened: Podcast?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)]

    private var shown: [Podcast] {
        let words = query.lowercased().split(separator: " ")
        return shows.filter { show in
            let held = "\(show.title) \(show.author ?? "")".lowercased()
            return words.allSatisfy { held.contains($0) }
        }
    }

    var body: some View {
        ScrollView {
            follow
            if let failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(shown) { show in
                    NavigationLink(value: show) { card(show) }
                        .buttonStyle(.plain)
                }
            }
            .padding(16)
            if loaded, shows.isEmpty, failure == nil {
                Text("No podcasts yet. Paste a show’s link from Apple Podcasts, its website, or its feed. xixo saves each new episode to your storage.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
        }
        .overlay {
            if !loaded {
                ProgressView()
            } else if !query.isEmpty, shown.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationDestination(item: $opened) { show in
            PodcastView(show: show, connection: connection).playerBar()
        }
        .onAppear { Task { await load() } }
        .refreshable { await load() }
    }

    private var follow: some View {
        HStack(spacing: 8) {
            TextField("Link to a show", text: $address)
                .plainTyping()
                .submitLabel(.go)
                .onSubmit { Task { await send() } }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(.quaternary.opacity(0.6), in: Capsule())
            Button {
                Task { await send() }
            } label: {
                Group {
                    if following { ProgressView() } else { Text("Follow").fontWeight(.semibold) }
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(.quaternary.opacity(0.6), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(following || said.isEmpty)
            .opacity(said.isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private var said: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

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

    private func send() async {
        guard !said.isEmpty, !following else { return }
        following = true
        defer { following = false }
        do {
            let show = try await connection.run(Operations.followPodcast, .init(address: said)).followPodcast.podcast
            address = ""
            failure = nil
            opened = show
        } catch {
            failure = error.localizedDescription
        }
    }

    private func load() async {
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
    @State private var opened: Set<String> = []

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
                chip("All episodes", on: !saved) { saved = false }
                chip("Saved", on: saved) { saved = true }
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

    private func chip(_ name: String, on: Bool, action: @escaping () -> Void) -> some View {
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

    private func note(_ said: String) -> some View {
        Text(said).font(.footnote).foregroundStyle(.secondary).padding(16)
    }

    private func row(_ episode: Episode) -> some View {
        let line = [episode.publishedAt?.formatted(date: .abbreviated, time: .omitted), episode.listened]
            .compactMap { $0 }.joined(separator: " · ")
        let wide = opened.contains(episode.id)

        return HStack(alignment: .top, spacing: 12) {
            key(episode)
            VStack(alignment: .leading, spacing: 3) {
                Text(episode.title).font(.body.weight(.semibold))
                Text(line).font(.footnote).foregroundStyle(.secondary)
                if episode.standing == .failed {
                    Text("This episode was not saved. \(episode.error ?? "")").font(.footnote).foregroundStyle(.red)
                }
                if let description = episode.description {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(wide ? nil : 2)
                        .contentShape(Rectangle())
                        .onTapGesture { if wide { opened.remove(episode.id) } else { opened.insert(episode.id) } }
                        .accessibilityAddTraits(.isButton)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func key(_ episode: Episode) -> some View {
        let track = Music.Track(episode, of: show, art: cover)
        let here = track != nil && music.track?.id == track?.id

        if let track {
            round(here && music.playing ? "pause.fill" : "play.fill",
                  "\(here && music.playing ? "Pause" : "Play") \(episode.title)") {
                if here, music.failure == nil {
                    music.toggle()
                } else {
                    Task { await music.play([track], at: 0, connection: connection) }
                }
            }
        } else if episode.standing == .saving {
            ProgressView().frame(width: 44, height: 44).accessibilityLabel("Saving")
        } else {
            round(episode.standing == .failed ? "arrow.clockwise" : "arrow.down.to.line",
                  "\(episode.standing == .failed ? "Try again to save" : "Save") \(episode.title)") {
                Task { await save(episode) }
            }
            .disabled(episode.standing == .saved)
            .opacity(episode.standing == .saved ? 0.4 : 1)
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
