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
    @State private var playing: Reference?
    @State private var connected = Page.empty
    @State private var opening: String?
    @State private var asking = false
    @State private var editingNote = false
    @State private var renaming = false
    @State private var draft = ""

    var body: some View {
        Group {
            if let feed {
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
            if let feed {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { draft = feed.shown; renaming = true } label: {
                            Label("Rename", systemImage: "character.cursor.ibeam")
                        }
                        Button { Clipboard.copy(link(feed)) } label: {
                            Label("Copy link", systemImage: "link")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis")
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
                }
            }
        }
        .sheet(isPresented: $editingNote) {
            Editor(title: "Note", text: $draft, multiline: true) {
                editingNote = false
                Task { await change { try await connection.run(Operations.note, .init(id: id, note: draft)) } }
            } cancel: { editingNote = false }
        }
        .sheet(isPresented: $renaming) {
            Editor(title: "Rename", text: $draft, multiline: false) {
                renaming = false
                Task { await change { try await connection.run(Operations.rename, .init(id: id, title: draft)) } }
            } cancel: { renaming = false }
        }
        .task(id: id) { await load() }
        .quickLookPreview($previewing)
        .player($playing, connection: connection)
    }

    private func loaded(_ feed: Feed) -> some View {
        List {
            Section {
                hero(feed)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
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

            if !feed.tags.isEmpty {
                Section("Tags") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(feed.tags) { tag in
                                NavigationLink(value: tag.id) {
                                    Text(tag.shown)
                                        .font(.subheadline)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(.quaternary, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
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

            ForEach(feed.groupedDetails, id: \.group) { group in
                Section(group.group) {
                    ForEach(group.details, id: \.self) { detail in
                        LabeledContent(detail.label, value: detail.value)
                            .lineLimit(4)
                    }
                }
            }

            if !feed.children.isEmpty {
                related("Inside it", feed.children)
            }

            if feed.thread.count > 1 {
                related("Thread", feed.thread)
            }
        }
        .navigationDestination(for: String.self) { id in
            FeedView(id: id, connection: connection)
        }
        .navigationDestination(for: ConnectedRoute.self) { route in
            ConnectedView(route: route, connection: connection)
        }
    }

    private func link(_ feed: Feed) -> URL {
        connection.origin.appending(path: "items/\(feed.id)")
    }

    private func hero(_ feed: Feed) -> some View {
        let look = feed.look

        return VStack(alignment: .leading, spacing: 16) {
            if let path = feed.original?.hiresUrl ?? feed.thumbnailUrl {
                Button {
                    if let original = feed.original { Task { await open(original) } }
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
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(feed.shown)")
            }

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
            }

            HStack(spacing: 8) {
                action("Ask", symbol: "sparkles") { asking = true }
                ShareLink(item: link(feed)) {
                    tile("Share", symbol: "square.and.arrow.up")
                }
                .buttonStyle(.borderless)
                action(feed.note?.isEmpty == false ? "Note" : "Add note", symbol: "square.and.pencil") {
                    draft = feed.note ?? ""
                    editingNote = true
                }
                if let original = feed.original {
                    action("Open", symbol: "arrow.up.forward.app", busy: opening == original.id) {
                        Task { await open(original) }
                    }
                    .disabled(original.goneAt != nil)
                }
            }
        }
    }

    private func action(_ title: String, symbol: String, busy: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            if busy {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                tile(title, symbol: symbol)
            }
        }
        .buttonStyle(.borderless)
    }

    private func tile(_ title: String, symbol: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.primary)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                Button("Open") { Task { await open(reference) } }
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
                failure = "This item is not in the catalog, or your sign-in cannot read it."
                return
            }
            feed = found
            connected = found.connectedCount > 0
                ? try await connection.run(Operations.connected, .init(connectedTo: id, limit: 12)).feeds
                : .empty
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }

    private func open(_ reference: Reference) async {
        if reference.plays {
            playing = reference
            return
        }

        opening = reference.id
        defer { opening = nil }

        do {
            let data = try await connection.data(at: reference.contentUrl)
            let folder = FileManager.default.temporaryDirectory.appending(path: "content/\(reference.id)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: reference.filename)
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
