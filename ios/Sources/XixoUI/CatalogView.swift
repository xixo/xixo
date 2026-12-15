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
    @State private var familyCounts: [Operations.SliceCount] = []
    @State private var shownType: String?
    @State private var families: Set<String> = []
    @AppStorage("catalogGrid") private var grid = false
    @State private var asking: Row?
    @State private var searched = RecentSearches.load()
    @AppStorage("syncOffered") private var syncOffered = false
    @State private var moreShown = false
    @State private var moreFailed = false
    @State private var loadedFor: String?
    @State private var showingRecordings = false
    @State private var showingTodos = false
    @State private var person: Person?

    var body: some View {
        NavigationStack {
            Group {
                if grid { tiles } else { list }
            }
            .opacity(loading && !query.isEmpty ? 0.4 : 1)
            .animation(.easeInOut(duration: 0.15), value: loading)
            .navigationTitle("xixo")
            .inlineTitle()
            .searchable(text: $query, prompt: "Search or ask")
            .searchSuggestions {
                if query.isEmpty {
                    ForEach(searched, id: \.self) { recent in
                        Label(recent, systemImage: "clock.arrow.circlepath").searchCompletion(recent)
                    }
                }
            }
            .onSubmit(of: .search) {
                if Prompt.reads(query) { askQuery() } else { searched = RecentSearches.add(query) }
            }
            .submitLabel(Prompt.reads(query) ? .send : .search)
            .plainTyping()
            .feedDestinations(connection: connection)
            .navigationDestination(item: $opened) { id in
                FeedView(id: id, connection: connection)
            }
            .navigationDestination(isPresented: $showingRecordings) {
                RecordingsView(connection: connection)
            }
            .navigationDestination(isPresented: $showingTodos) {
                TodosView(connection: connection)
            }
            .onChange(of: store.pending, initial: true) { _, route in
                if case .item(let id) = route, store.take(route!) { opened = id }
                if route == .recordings, store.take(.recordings) { showingRecordings = true }
                if route == .todos, store.take(.todos) { showingTodos = true }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    XixoMark()
                }
                ToolbarItem(placement: .primaryAction) {
                    AddMenu(connection: connection) { landed in
                        await load()
                        if let landed { opened = landed }
                    }
                }
                ToolbarItem(placement: .leadingBar) {
                    Button { showingSettings = true } label: {
                        AccountBadge(person: person)
                    }
                    .buttonStyle(.plain)
                }
            }
            .task { person = await connection.account().person }
            .overlay { empty }
            .refreshable { await load() }
            .task(id: narrowed) {
                let wanted = narrowed
                guard loadedFor != wanted else { return }
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                await load()
                if failure == nil { loadedFor = wanted }
            }
            .task {
                guard kinds.isEmpty else { return }
                do {
                    kinds = try await connection.run(Operations.types, Empty()).types.sorted { $0.count > $1.count }
                    familyCounts = try await connection.run(Operations.kindCounts, Empty()).sliceCounts.kind
                        .filter { $0.count > 0 }.sorted { $0.count > $1.count }
                    Trace.log("kinds \(kinds.count) families \(familyCounts.map { "\($0.key)=\($0.count)" }.joined(separator: " "))")
                } catch {
                    Trace.log("types error \(error)")
                }
            }
            .sheet(item: $asking) { row in
                NavigationStack {
                    AskView(connection: connection, about: row)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { asking = nil }
                            }
                        }
                        .feedDestinations(connection: connection)
                }
            }
            .sheet(isPresented: Binding(get: { store.section == .ask }, set: { if !$0 { store.section = .catalog } })) {
                NavigationStack {
                    AskView(connection: connection)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { store.section = .catalog }
                            }
                        }
                        .feedDestinations(connection: connection)
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(connection: connection)
            }
        }
    }

    private var narrowed: String {
        "\(query)|\(shownType ?? "")|\(families.sorted().joined(separator: ","))"
    }

    private var typesWanted: [String]? {
        shownType.map { [$0] }
    }

    private var sliceWanted: Operations.SliceVariables? {
        Operations.SliceVariables(kinds: families)
    }

    private var unnarrowed: Bool {
        shownType == nil && families.isEmpty
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { grid.toggle() } label: {
                    Image(systemName: grid ? "list.bullet" : "square.grid.3x3")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.quaternary, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(grid ? "Show as a list" : "Show as a grid")
                Button { showingTodos = true } label: {
                    Image(systemName: Look.todo.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Look.todo.tint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Look.todo.tint.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Look.todo.name)
                chip("All", selected: unnarrowed) { shownType = nil; families = [] }
                ForEach(familyCounts.prefix(8), id: \.key) { counted in
                    chip("\(Family.named(counted.key)) \(Counts.short(counted.count))", selected: families.contains(counted.key)) {
                        shownType = nil
                        if families.contains(counted.key) { families.remove(counted.key) } else { families.insert(counted.key) }
                    }
                }
                ForEach(kinds.filter { Kind(type: $0.type) != .file }, id: \.type) { counted in
                    chip("\(Kind.named(counted.type)) \(Counts.short(counted.count))", selected: shownType == counted.type) {
                        families = []
                        shownType = shownType == counted.type ? nil : counted.type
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
        if let failure, rows.isEmpty {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else if loading && (rows.isEmpty || !query.isEmpty) {
            VStack {
                if !query.isEmpty {
                    searching
                    Spacer()
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
        } else if rows.isEmpty {
            if query.isEmpty {
                ContentUnavailableView("Nothing in xixo yet", systemImage: "tray",
                                       description: Text("Tap the plus button to add a note, a photo, or a file."))
            } else {
                ContentUnavailableView.search(text: query)
                    .allowsHitTesting(false)
            }
        }
    }

    private var searching: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Searching\u{2026}")
                .font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .padding(.top, 8)
    }

    private var days: [Day] {
        let facets = shownType.map { [Kind.tag, Kind.mime].contains(Kind(type: $0)) } ?? false
        return query.isEmpty && !facets ? Day.group(rows) : [Day(id: .distantPast, title: nil, rows: rows)]
    }

    private var list: some View {
        List {
            if kinds.count > 1 || !familyCounts.isEmpty {
                filters
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowSeparator(.hidden)
            }

            if let failure, !rows.isEmpty {
                failed(failure)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }

            if !query.isEmpty {
                askInstead
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
            #if os(iOS)
            if query.isEmpty { phoneSync }
            #endif

            ForEach(days) { day in
                Section {
                    ForEach(day.rows) { row in
                        NavigationLink(value: row.id) {
                            RowCell(row: row, connection: connection)
                        }
                        .contextMenu { actions(for: row) }
                    }
                } header: {
                    if let title = day.title {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .textCase(nil)
                    }
                }
            }

            if hasMore { more }
        }
        .listStyle(.plain)
    }

    private var tiles: some View {
        ScrollView {
            VStack(spacing: 10) {
                if kinds.count > 1 || !familyCounts.isEmpty { filters }

                if let failure, !rows.isEmpty {
                    failed(failure).padding(.horizontal)
                }

                if !query.isEmpty {
                    askInstead.padding(.horizontal)
                }
                #if os(iOS)
                if query.isEmpty {
                    phoneSync.padding(.horizontal)
                }
                #endif
            }
            .padding(.vertical, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2,
                      pinnedViews: [.sectionHeaders]) {
                ForEach(days) { day in
                    Section {
                        ForEach(day.rows) { row in
                            NavigationLink(value: row.id) {
                                Tile(row: row, connection: connection)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { actions(for: row) }
                        }
                    } header: {
                        if let title = day.title { DayHeader(title: title) }
                    }
                }
            }

            if hasMore { more.padding() }
        }
    }

    #if os(iOS)
    @ViewBuilder
    private var phoneSync: some View {
        let sync = PhoneSync.shared

        if sync.busy {
            SyncCard(sync: sync) { Task { await store.syncPhone(retrying: true) } }
                .listRowSeparator(.hidden)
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
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .listRowSeparator(.hidden)
        }
    }
    #endif

    private var askInstead: some View {
        Button(action: askQuery) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.purple.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ask xixo").font(.subheadline.weight(.semibold))
                    Text(query).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.purple)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ask xixo: \(query)")
    }

    private func failed(_ failure: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(failure).font(.footnote).lineLimit(3)
            Spacer(minLength: 0)
            Button("Try again") { Task { await load() } }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func askQuery() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        searched = RecentSearches.add(text)
        store.ask(text)
        query = ""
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
            if moreFailed {
                Button("Load more") { Task { await loadMore() } }
            } else {
                ProgressView()
            }
            Spacer()
        }
        .frame(minHeight: 44)
        .onScrollVisibilityChange(threshold: 0.1) { moreShown = $0 }
        .task(id: "\(moreShown)|\(nextCursor ?? "")") {
            guard moreShown, !moreFailed else { return }
            await loadMore()
        }
    }

    private func load() async {
        loading = true
        failure = nil
        defer { loading = false }

        if rows.isEmpty, query.isEmpty, unnarrowed, let saved = CatalogCache.saved(for: connection.origin) {
            rows = saved.rows
            total = saved.total
        }

        Trace.log("catalog load start \(narrowed) cached=\(rows.count)")
        let began = Date.now
        defer { Trace.log("catalog load end after \(Date.now.timeIntervalSince(began))s rows=\(rows.count) failure=\(failure ?? "")") }
        do {
            if query.isEmpty {
                let result = try await connection.run(Operations.catalog, .init(types: typesWanted, slice: sliceWanted))
                Trace.log("catalog answered \(result.feeds.nodes.count) of \(result.feeds.total)")
                tenant = result.tenant ?? tenant
                show(result.feeds, appending: false)
                if unnarrowed { CatalogCache.save(rows, total: total, origin: connection.origin) }
            } else {
                let result = try await connection.run(Operations.search, .init(query: query, types: typesWanted, slice: sliceWanted))
                show(result.search, appending: false)
            }
        } catch where error.isCancellation {
        } catch {
            Trace.log("catalog load error \(error)")
            failure = store.failed(error)
        }
    }

    private func loadMore() async {
        while loading {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return }
        }
        guard hasMore, let after = nextCursor else { return }

        loading = true
        moreFailed = false
        defer { loading = false }

        do {
            if query.isEmpty {
                show(try await connection.run(Operations.catalog, .init(types: typesWanted, slice: sliceWanted, after: after)).feeds, appending: true)
            } else {
                show(try await connection.run(Operations.search, .init(query: query, types: typesWanted, slice: sliceWanted, after: after)).search, appending: true)
            }
        } catch where error.isCancellation {
        } catch {
            Trace.log("catalog more error \(error)")
            _ = store.failed(error)
            moreFailed = true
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
