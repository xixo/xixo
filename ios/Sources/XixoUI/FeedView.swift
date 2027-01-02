import QuickLook
import SwiftUI
import Masks
import XixoKit

struct FeedView: View {
    let id: String
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var feed: Feed?
    @State private var failure: String?
    @State private var previewing: URL?
    @State private var playing: Media?
    @State private var viewing: Media?
    @State private var showingDetails = false
    @State private var connected = Page.empty
    @State private var opening: String?
    @State private var asking = false
    @State private var editingNote = false
    @State private var renaming = false
    @State private var tagging = false
    @State private var openedTag: String?
    @State private var draft = ""
    @State private var reading: AttributedString?
    @State private var episode: EpisodePage?
    @State private var showingFile = false

    private var staged: some View {
        Label("Not stored yet. xixo holds it while a pass reads it and picks the place it belongs in.", systemImage: "clock")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    var body: some View {
        Group {
            if let episode, !showingFile {
                EpisodeView(page: episode, connection: connection)
            } else if let feed, feed.asked {
                AskView(connection: connection, thread: feed.id)
            } else if let feed, feed.kind == .tag {
                TagView(tag: feed, connection: connection)
            } else if let feed {
                loaded(feed)
            } else if let failure {
                ContentUnavailableView {
                    Label("Could not open this item", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("")
        .inlineTitle()
        .toolbar {
            if let feed, !feed.asked {
                ToolbarItem(placement: .primaryAction) {
                    Button { asking = true } label: {
                        Label("Ask", systemImage: "sparkles")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if episode != nil {
                            Button { showingFile.toggle() } label: {
                                Label(showingFile ? "Show episode" : "Show file", systemImage: showingFile ? "mic" : "doc")
                            }
                        }
                        if let media = feed.media {
                            Button { Task { await open(media) } } label: {
                                Label(media.plays ? "Play" : "Open", systemImage: media.plays ? "play" : "arrow.up.forward.app")
                            }
                            .disabled(media.gone)
                        }
                        Button {
                            draft = feed.note ?? ""
                            editingNote = true
                        } label: {
                            Label(feed.note?.isEmpty == false ? "Edit note" : "Add note", systemImage: "square.and.pencil")
                        }
                        ShareLink(item: link(feed))
                        Button { Clipboard.copy(link(feed)) } label: {
                            Label("Copy link", systemImage: "link")
                        }
                        Button { draft = feed.shown; renaming = true } label: {
                            Label("Rename", systemImage: "character.cursor.ibeam")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $asking) {
            if let feed {
                NavigationStack {
                    AskView(connection: connection, about: Row(feed: feed))
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { asking = false }
                            }
                        }
                        .feedDestinations(connection: connection)
                }
            }
        }
        .sheet(isPresented: $editingNote) {
            Editor(title: "Note", text: $draft, multiline: true) {
                editingNote = false
                Task { await change { try await connection.run(Operations.note, .init(id: id, note: draft)) } }
            } cancel: { editingNote = false }
        }
        .sheet(isPresented: $tagging) {
            TagPicker(connection: connection, already: feed?.tags.map(\.shown) ?? []) { name in
                Task { await change { try await connection.run(Operations.tag, .init(ids: [id], tag: name)) } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $renaming) {
            Editor(title: "Rename", text: $draft, multiline: false) {
                renaming = false
                Task { await change { try await connection.run(Operations.rename, .init(id: id, title: draft)) } }
            } cancel: { renaming = false }
        }
        .navigationDestination(item: $openedTag) { tag in
            FeedView(id: tag, connection: connection).playerBar()
        }
        .task(id: id) { await load() }
        .quickLookPreview($previewing)
        .player($playing, titled: feed?.shown, feed: id, connection: connection)
        .viewer($viewing, feed: feed, connection: connection)
    }

    private func loaded(_ feed: Feed) -> some View {
        List {
            Section {
                hero(feed)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if let reading {
                Section {
                    Text(reading)
                        .textSelection(.enabled)
                        .padding(.vertical, 4)
                }
            }

            if feed.mime == "message/rfc822" {
                EmailReader(id: feed.id, connection: connection)
            }

            if let summary = feed.summary, !summary.isEmpty {
                Section("Summary") {
                    Text(summary)
                }
            } else if let waiting = feed.unsummarized, !waiting.isEmpty {
                Section("Summary") {
                    Text(waiting).foregroundStyle(.secondary)
                }
            }

            if let note = feed.note, !note.isEmpty {
                Section("Note") {
                    Text(note)
                }
            }

            if ![Kind.tag, .mime, .address].contains(feed.kind) {
                Section("Tags") {
                    TagChips(tags: feed.tags) { tag in
                        openedTag = tag.id
                    } add: {
                        tagging = true
                    } remove: { tag in
                        Task { await change { try await connection.run(Operations.tag, .init(ids: [id], tag: tag.key, tagged: false)) } }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }

            if !feed.placements.isEmpty {
                Section("Where it lives") {
                    ForEach(feed.placements) { reference in
                        referenceRow(reference)
                    }
                }
            }

            if !connected.nodes.isEmpty {
                Section {
                    ForEach(connected.nodes) { row in
                        NavigationLink(value: row.id) {
                            RowCell(row: row, connection: connection)
                        }
                    }
                    if connected.hasMore {
                        NavigationLink(value: ConnectedRoute(id: feed.id, title: feed.shown)) {
                            Text("Show all \(Counts.short(connected.total))")
                        }
                    }
                } header: {
                    Text("Connected")
                }
            }

            if !feed.children.isEmpty {
                related("Inside it", feed.children)
            }

            if feed.thread.count > 1 {
                related("Thread", feed.thread)
            }

            if !feed.details.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showingDetails) {
                        ForEach(feed.groupedDetails, id: \.group) { group in
                            Text(group.group)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                                .listRowSeparator(.hidden)
                            ForEach(group.details, id: \.self) { detail in
                                LabeledContent(detail.label, value: detail.value)
                                    .lineLimit(4)
                            }
                        }
                    } label: {
                        Label("Details", systemImage: "info.circle")
                    }
                }
            }
        }
    }

    private func link(_ feed: Feed) -> URL {
        connection.origin.appending(path: "items/\(feed.id)")
    }

    private func hero(_ feed: Feed) -> some View {
        let look = feed.look

        return VStack(alignment: .leading, spacing: 16) {
            if let path = feed.media?.hiresUrl ?? feed.thumbnailUrl {
                Button {
                    if let media = feed.media { Task { await open(media) } }
                } label: {
                    Picture(path: path, connection: connection)
                        .frame(maxWidth: .infinity, maxHeight: 460)
                        .overlay(alignment: .bottomLeading) {
                            if let badge = look.badge {
                                Image(systemName: badge)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 4)
                                    .padding(12)
                            }
                        }
                        .overlay {
                            if let media = feed.media, opening == media.id {
                                ProgressView().tint(.white)
                                    .padding(12)
                                    .background(.black.opacity(0.45), in: Circle())
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(feed.shown)")
            } else if let media = feed.media, media.plays {
                Button { Task { await open(media) } } label: {
                    ZStack {
                        look.tint.opacity(0.18)
                        if opening == media.id {
                            ProgressView()
                        } else {
                            Image(systemName: "play.fill")
                                .font(.largeTitle)
                                .foregroundStyle(look.tint)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(media.gone)
                .accessibilityLabel("Play \(feed.shown)")
            }

            if let email = feed.email {
                VStack(alignment: .leading, spacing: 10) {
                    EmailHeading(email: email, added: feed.createdAt)
                    if feed.staged { staged }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            } else {
            VStack(alignment: .leading, spacing: 6) {
                Label(look.name, systemImage: look.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(look.tint)
                Text(feed.shown)
                    .font(.title2.weight(.bold))
                    .lineLimit(3)
                Text("Added \(feed.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if feed.staged { staged.padding(.top, 4) }
            }
            .padding(.horizontal, 16)
            }
        }
    }

    private func related(_ title: String, _ rows: [Row]) -> some View {
        Section(title) {
            ForEach(rows) { row in
                NavigationLink(value: row.id) {
                    RowCell(row: row, connection: connection)
                }
            }
        }
    }

    private func referenceRow(_ reference: Reference) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(reference.filename)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(reference.resource.key)
                    if let bytes = reference.bytes {
                        Text("·")
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                    }
                    if reference.goneAt != nil {
                        Text("·")
                        Text("gone")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer()

            if opening == reference.id {
                ProgressView()
            } else {
                Button("Open") { Task { await open(reference.media) } }
                    .buttonStyle(.bordered)
                    .disabled(reference.goneAt != nil)
            }
        }
    }

    private func change<T: Sendable>(_ run: () async throws -> T) async {
        do {
            _ = try await run()
            await load()
        } catch {
            failure = store.failed(error)
        }
    }

    private func load() async {
        failure = nil

        do {
            guard let found = try await connection.run(Operations.feed, .init(id: id)).feed else {
                failure = "xixo doesn't have this item, or your account can't open it."
                return
            }
            if found.mime?.hasPrefix("audio/") == true,
               let held = try? await connection.run(Operations.episodeOf, .init(id: id)).feed?.episode, let show = held.podcast {
                episode = EpisodePage(episode: held, show: show)
            }
            feed = found
            reading = await read(found.media)
            connected = found.connectedCount > 0
                ? try await connection.run(Operations.connected, .init(connectedTo: id, limit: 12)).feeds
                : .empty
        } catch where error.isCancellation {
        } catch {
            failure = store.failed(error)
        }
    }

    private func read(_ media: Media?) async -> AttributedString? {
        guard let media, media.contentType.hasPrefix("text/"), !media.gone,
              let data = try? await connection.data(at: media.contentUrl) else { return nil }

        let text = String(decoding: data.prefix(Self.readable), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let shown = data.count > Self.readable ? text + "…" : text
        guard media.contentType == "text/markdown",
              let marked = try? AttributedString(markdown: shown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        else { return AttributedString(shown) }
        return marked
    }

    private static let readable = 200_000

    private func listen(to media: Media) async {
        if let episode = try? await connection.run(Operations.episodeOf, .init(id: id)).feed?.episode, let show = episode.podcast {
            await Music.shared.play(episode, of: show, connection: connection)
            return
        }

        let song = try? await connection.run(Operations.songOf, .init(id: id)).feed?.track
        if let key = song?.albumKey,
           let album = try? await connection.run(Operations.album, .init(key: key)).album {
            let tracks = MusicLibrary.once(album.tracks, keeping: song?.id).compactMap { Music.Track($0, art: album.artUrl) }
            if let place = tracks.firstIndex(where: { $0.media.id == media.id }) {
                await Music.shared.play(tracks, at: place, connection: connection)
                return
            }
        }

        let single = Music.Track(media: media, title: song?.title ?? feed?.shown ?? media.filename, artist: song?.artist,
                                 album: song?.album, thumbnail: feed?.thumbnailUrl)
        await Music.shared.play([single], at: 0, connection: connection)
    }

    private func open(_ media: Media) async {
        if media.contentType.hasPrefix("audio/") {
            await listen(to: media)
            return
        }

        if media.plays {
            Music.shared.pause()
            playing = media
            return
        }

        if media.isImage {
            viewing = media
            return
        }

        opening = media.id
        defer { opening = nil }

        do {
            let data = try await connection.data(at: media.contentUrl)
            let folder = FileManager.default.temporaryDirectory.appending(path: "content/\(media.id)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: media.filename)
            try data.write(to: file, options: .atomic)
            previewing = file
        } catch {
            failure = store.failed(error)
        }
    }
}

struct Editor: View {
    let title: String
    @Binding var text: String
    let multiline: Bool
    let save: () -> Void
    let cancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if multiline {
                    TextField(title, text: $text, axis: .vertical)
                        .lineLimit(5...20)
                        .focused($focused)
                } else {
                    TextField(title, text: $text)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
            }
            .navigationTitle(title)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!multiline && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }
}

extension View {
    func feedDestinations(connection: Connection) -> some View {
        navigationDestination(for: String.self) { id in
            FeedView(id: id, connection: connection).playerBar()
        }
        .navigationDestination(for: Album.self) { album in
            MusicPageView(page: .album(album), connection: connection)
        }
        .navigationDestination(for: Artist.self) { artist in
            MusicPageView(page: .artist(artist), connection: connection)
        }
        .navigationDestination(for: Sender.self) { sender in
            SenderView(sender: sender, connection: connection).playerBar()
        }
        .navigationDestination(for: Shown.self) { item in
            ShownView(asked: item, connection: connection).playerBar()
        }
        .podcastDestinations(connection)
        .navigationDestination(for: ConnectedRoute.self) { route in
            ConnectedView(route: route, connection: connection).playerBar()
        }
    }
}
