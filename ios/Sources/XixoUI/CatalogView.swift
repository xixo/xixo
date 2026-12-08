import SwiftUI
import Masks
import XixoKit

struct CatalogView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var rows: [Row] = []
    @State private var total = 0
    @State private var nextCursor: String?
    @State private var hasMore = false
    @State private var loading = false
    @State private var failure: String?
    @State private var tenant: Tenant?
    @State private var showingSettings = false
    @State private var opened: String?
    @State private var kinds: [Operations.TypesResult.Count] = []
    @State private var kind: String?
    @AppStorage("catalogGrid") private var grid = false
    @State private var asking: Row?
    @State private var searched = RecentSearches.load()
    @AppStorage("syncOffered") private var syncOffered = false
    @State private var page: Pages?

    var body: some View {
        NavigationStack {
            Group {
                if grid { tiles } else { list }
            }
            .navigationTitle(tenant?.name ?? "xixo")
            .searchable(text: $query, prompt: "Search your catalog")
            .searchSuggestions {
                if query.isEmpty {
                    ForEach(searched, id: \.self) { recent in
                        Label(recent, systemImage: "clock.arrow.circlepath").searchCompletion(recent)
                    }
                }
            }
            .onSubmit(of: .search) { searched = RecentSearches.add(query) }
            .plainTyping()
            .navigationDestination(for: String.self) { id in
                FeedView(id: id, connection: connection)
            }
            .navigationDestination(item: $opened) { id in
                FeedView(id: id, connection: connection)
            }
            .onChange(of: store.pending, initial: true) { _, route in
                if case .item(let id) = route, store.take(route!) { opened = id }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        grid.toggle()
                    } label: {
                        Label(grid ? "Show as a list" : "Show as a grid", systemImage: grid ? "list.bullet" : "square.grid.3x3")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    AddMenu(connection: connection) { landed in
                        await load()
                        if let landed { opened = landed }
                    }
                }
                ToolbarItem(placement: .leadingBar) {
                    Menu {
                        Button { showingSettings = true } label: {
                            Label("Account", systemImage: "person.crop.circle")
                        }
                        Divider()
                        PageLinks(opened: $page)
                    } label: {
                        Label("Account", systemImage: "person.crop.circle")
                    }
                }
            }
            .overlay { empty }
            .refreshable { await load() }
            .task(id: "\(query)|\(kind ?? "")") {
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                await load()
            }
            .task { kinds = (try? await connection.run(Operations.types, Empty()).types.sorted { $0.count > $1.count }) ?? [] }
            .sheet(item: $asking) { row in
                NavigationStack {
                    AskView(connection: connection, about: row)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { asking = nil }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(connection: connection)
            }
            .webPages($page, connection: connection)
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", selected: kind == nil) { kind = nil }
                ForEach(kinds.prefix(8), id: \.type) { counted in
                    chip("\(Kind.named(counted.type)) \(counted.count)", selected: kind == counted.type) {
                        kind = kind == counted.type ? nil : counted.type
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.25)) : AnyShapeStyle(.quaternary), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var empty: some View {
        if let failure {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else if rows.isEmpty && !loading {
            if query.isEmpty {
                ContentUnavailableView("Nothing in the catalog yet", systemImage: "tray",
                                       description: Text("Add a place or share something to xixo to start."))
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private var list: some View {
        List {
            if kinds.count > 1 {
                filters
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowSeparator(.hidden)
            }

            if !query.isEmpty { askInstead }
            #if os(iOS)
            if query.isEmpty { phoneSync }
            #endif

            ForEach(rows) { row in
                NavigationLink(value: row.id) {
                    RowCell(row: row, connection: connection)
                }
                .contextMenu { actions(for: row) }
            }

            if hasMore { more }
        }
        .listStyle(.plain)
    }

    private var tiles: some View {
        ScrollView {
            if kinds.count > 1 {
                filters.padding(.vertical, 4)
            }

            if !query.isEmpty {
                askInstead.padding(.horizontal)
            }
            #if os(iOS)
            if query.isEmpty {
                phoneSync.padding(.horizontal)
            }
            #endif

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 12) {
                ForEach(rows) { row in
                    NavigationLink(value: row.id) {
                        Tile(row: row, connection: connection)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { actions(for: row) }
                }
            }
            .padding(.horizontal)

            if hasMore { more.padding() }
        }
    }

    #if os(iOS)
    @ViewBuilder
    private var phoneSync: some View {
        let sync = PhoneSync.shared

        if sync.busy {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    if sync.moving {
                        ProgressView()
                    } else {
                        Image(systemName: sync.canSend ? "pause.circle" : "wifi.slash").foregroundStyle(.secondary)
                    }
                    Text(syncing(sync)).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if !sync.moving && sync.canSend {
                        Button("Sync now") { Task { await store.syncPhone(retrying: true) } }
                            .font(.subheadline)
                    }
                }
                if !sync.moving, let told = sync.ledger.lastTold {
                    Text(told).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } else if !sync.photos && !syncOffered {
            VStack(alignment: .leading, spacing: 10) {
                Label("Sync this phone", systemImage: "arrow.triangle.2.circlepath")
                    .font(.headline)
                Text("Keep every photo, video, and voice memo from this phone in xixo. They upload over Wi-Fi in the background, and nothing is uploaded twice.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Turn on sync") {
                        syncOffered = true
                        Task { if await sync.turnOnPhotos() { await store.syncPhone() } }
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Not now") { syncOffered = true }
                        .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func syncing(_ sync: PhoneSync) -> String {
        var parts: [String] = []
        if sync.waiting > 0 { parts.append("\(sync.waiting.formatted()) photos to sync") }
        if sync.memos > 0 { parts.append(sync.memos == 1 ? "1 voice memo" : "\(sync.memos) voice memos") }
        if parts.isEmpty { parts.append("Uploading \(sync.inFlight)") }
        let summary = parts.joined(separator: ", ")
        return sync.waitingFor.map { "\($0). \(summary)" } ?? summary
    }
    #endif

    private var askInstead: some View {
        Button {
            searched = RecentSearches.add(query)
            store.ask(query)
        } label: {
            Label {
                Text("Ask xixo: \u{201C}\(query)\u{201D}").lineLimit(2)
            } icon: {
                Image(systemName: "sparkles")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.tint)
    }

    @ViewBuilder
    private func actions(for row: Row) -> some View {
        let link = connection.origin.appending(path: "items/\(row.id)")

        Button { asking = row } label: {
            Label("Ask about this", systemImage: "sparkles")
        }
        ShareLink(item: link) {
            Label("Share link", systemImage: "square.and.arrow.up")
        }
        Button { Clipboard.copy(link) } label: {
            Label("Copy link", systemImage: "link")
        }
    }

    private var more: some View {
        HStack {
            Spacer()
            ProgressView()
            Spacer()
        }
        .task { await loadMore() }
    }

    private func load() async {
        loading = true
        failure = nil
        defer { loading = false }

        if rows.isEmpty, query.isEmpty, kind == nil, let saved = CatalogCache.saved(for: connection.origin) {
            rows = saved.rows
            total = saved.total
        }

        do {
            if query.isEmpty {
                let result = try await connection.run(Operations.catalog, .init(types: kind.map { [$0] }))
                tenant = result.tenant ?? tenant
                show(result.feeds, appending: false)
                if kind == nil { CatalogCache.save(rows, total: total, origin: connection.origin) }
            } else {
                let result = try await connection.run(Operations.search, .init(query: query, types: kind.map { [$0] }))
                show(result.search, appending: false)
            }
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }

    private func loadMore() async {
        guard hasMore, !loading, let after = nextCursor else { return }

        loading = true
        defer { loading = false }

        do {
            if query.isEmpty {
                show(try await connection.run(Operations.catalog, .init(types: kind.map { [$0] }, after: after)).feeds, appending: true)
            } else {
                show(try await connection.run(Operations.search, .init(query: query, types: kind.map { [$0] }, after: after)).search, appending: true)
            }
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }

    private func show(_ page: Page, appending: Bool) {
        var seen = Set(appending ? rows.map(\.id) : [])
        let fresh = page.nodes.filter { seen.insert($0.id).inserted }

        rows = appending ? rows + fresh : fresh
        #if os(iOS)
        Spotlight.index(fresh)
        #endif
        total = page.total
        nextCursor = page.nextCursor
        hasMore = page.hasMore && page.nextCursor != nil
    }
}
