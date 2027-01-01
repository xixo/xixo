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
    @State private var visiting: AccountPage?
    @State private var opened: String?
    @State private var kinds: [Operations.TypesResult.Count] = []
    @State private var kindsAsked = false
    @State private var familyCounts: [Operations.SliceCount]?
    @AppStorage("catalogGrid") private var grid = false
    @State private var asking: Row?
    @AppStorage("syncOffered") private var syncOffered = false
    @State private var moreShown = false
    @State private var moreFailed = false
    @State private var loadedFor: String?
    @State private var showingRecordings = false
    @State private var showingAsks = false
    @State private var searchOpen = false
    @State private var showingFront = false
    @State private var showingPlayer = false
    @State private var visitNext: AccountPage?
    @State private var filters: [Filter] = []
    @State private var oldest = false
    @State private var folders: [Place] = []
    @State private var todos: CategoryCards.Todos?
    @State private var albums: [Album]?
    @State private var albumsFailure: String?
    @State private var podcasts: Int?
    @State private var browseNext = false
    @State private var videos: Int?
    @State private var person: Person?
    @State private var videosAsked = false
    @State private var countsAsked = false
    @State private var keptCards: [CategoryCards.Card]?

    var body: some View {
        NavigationStack {
            Group {
                if showsTodos {
                    TodosView(connection: connection, embedded: true) { todos = .init(open: $0) }
                } else if showsMusic {
                    AlbumsView(albums: albums, failure: albumsFailure, query: query, connection: connection, reload: loadAlbums)
                } else if showsMail {
                    EmailView(connection: connection) { AnyView(actions(for: $0)) }
                } else if showsVideos {
                    VideosView(query: query, connection: connection) { videos = $0 }
                } else if showsPodcasts {
                    PodcastsView(query: query, connection: connection, find: { searchOpen = true }) { podcasts = $0 }
                } else if showsTags {
                    List { TagsList(connection: connection) }
                        .listStyle(.plain)
                } else if grid, !rows.allSatisfy({ $0.email != nil }) {
                    tiles
                } else {
                    list
                }
            }
            .refreshable {
                if showsEmail { await connection.checkMail() } else { await connection.checkMail(waiting: 0) }
                await load()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if asks {
                    askInstead
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
            .opacity(loading && !query.isEmpty && !showsMusic && !showsPodcasts && !showsVideos ? 0.4 : 1)
            .overlay { if !showsTodos && !showsTags && !showsMusic && !showsPodcasts && !showsVideos && !showsMail { empty } }
            .modifier(PlayerBar(place: nil, overToolbar: true, open: $showingPlayer))
            .animation(.easeInOut(duration: 0.15), value: loading)
            .navigationTitle(showsEmail ? "Email" : "xixo")
            .inlineTitle()
            .searchable(text: $query, isPresented: $searchOpen, prompt: prompt)
            .modifier(HomeBar(
                front: FrontButton(filtersOn: filtersOn) { showingFront = true },
                play: { showingPlayer = true },
                add: AddMenu(connection: connection, see: see) { landed in
                    await load()
                    if let landed { opened = landed }
                }
            ))
            .sheet(isPresented: $showingFront, onDismiss: {
                visiting = visitNext
                visitNext = nil
                #if os(iOS)
                if browseNext { Browser.shared.browse() }
                #endif
                browseNext = false
            }) {
                FrontSheet(cards: featured, chosen: filters, filtersOn: filtersOn, form: filterForm, person: person, open: turn) {
                    query = ""
                    filters = []
                } visit: { page in
                    visitNext = page
                }
            }
            .onSubmit(of: .search) {
                if asks { askQuery() }
            }
            .submitLabel(asks ? .send : .search)
            .plainTyping()
            .feedDestinations(connection: connection)
            .navigationDestination(item: $opened) { id in
                FeedView(id: id, connection: connection).playerBar()
            }
            .navigationDestination(isPresented: $showingRecordings) {
                RecordingsView(connection: connection).playerBar()
            }
            .navigationDestination(isPresented: $showingAsks) {
                AsksView(connection: connection).playerBar()
            }
            .onChange(of: store.pending, initial: true) { _, route in
                if case .item(let id) = route, store.take(route!) { opened = id }
                if route == .recordings, store.take(.recordings) { showingRecordings = true }
                if route == .todos, store.take(.todos) {
                    query = ""
                    searchOpen = false
                    filters = [.todos]
                }
            }
            .task { person = await connection.account().person }
            .onChange(of: settled, initial: true) { _, cards in
                if let cards {
                    CategoryCards.keep(cards, for: connection.origin)
                } else if keptCards == nil {
                    keptCards = CategoryCards.kept(for: connection.origin)
                }
            }
            .task {
                if let counted = await CategoryCards.todos(connection) { todos = counted }
            }
            .task { await loadAlbums() }
            .task {
                if let found = try? await connection.run(Operations.podcasts, Empty()).podcasts { podcasts = found.count }
            }
            .task {
                if let counted = try? await connection.run(Operations.showCounts) { videos = counted.movies.count + counted.tv.count }
                videosAsked = true
            }
            .task { await followView() }
            .task(id: narrowed) {
                let wanted = narrowed
                showSaved()
                guard kindsAsked, loadedFor != wanted else { return }
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                await load()
            }
            .task {
                guard kinds.isEmpty else { return }
                do {
                    kinds = try await connection.run(Operations.types, Empty()).withoutAsks.sorted { $0.count > $1.count }
                    kindsAsked = true
                    familyCounts = try await connection.run(Operations.kindCounts, Empty()).sliceCounts.kind
                        .filter { $0.count > 0 }.sorted { $0.count > $1.count }
                    folders = try await connection.run(Operations.places, Empty()).resources
                        .filter { $0.type == "filesystem" }
                        .sorted { $0.shown.localizedStandardCompare($1.shown) == .orderedAscending }
                    countsAsked = true
                    Trace.log("kinds \(kinds.count) families \((familyCounts ?? []).map { "\($0.key)=\($0.count)" }.joined(separator: " "))")
                } catch where error.isCancellation {
                } catch {
                    kindsAsked = true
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
            .sheet(item: $visiting) { page in
                switch page {
                case .resources: ResourcesView(connection: connection).closable { visiting = nil }
                case .settings: ServerSettingsView(connection: connection).closable { visiting = nil }
                case .account: SettingsView(connection: connection)
                }
            }
        }
        .environment(\.albums, albums ?? [])
    }

    private var narrowed: String {
        "\(query)|\(filters.map(\.id).joined(separator: ","))|\(oldest)|\(kindsAsked)"
    }

    private var shownType: String? {
        filters.lazy.compactMap { token -> String? in
            if case .kind(let type, _) = token { return type }
            return nil
        }.first
    }

    private var scope: [String] {
        filters.lazy.compactMap { filter -> [String]? in
            if case .family(let keys, _) = filter { return keys }
            return nil
        }.first ?? []
    }

    private var within: String? {
        filters.lazy.compactMap { token -> String? in
            if case .within(let key) = token { return key }
            return nil
        }.first
    }

    private var analysis: String? {
        filters.lazy.compactMap { token -> String? in
            if case .analysis(let key) = token { return key }
            return nil
        }.first
    }

    private var folder: Place? {
        filters.lazy.compactMap { token -> Place? in
            if case .folder(let place) = token { return place }
            return nil
        }.first
    }

    private var showsTags: Bool {
        query.isEmpty && shownType.map { Kind(type: $0) == .tag } == true
    }

    private var showsTodos: Bool {
        filters.contains(.todos) && query.isEmpty
    }

    private var showsMusic: Bool {
        filters.contains(.music)
    }

    private var showsEmail: Bool {
        scope == ["email"]
    }

    private var showsMail: Bool {
        showsEmail && query.isEmpty && filters.count == 1 && !oldest
    }

    private var prompt: String {
        if showsEmail { return "Search email" }
        if showsVideos { return "Find a movie or a show" }
        guard showsPodcasts else { return "Search or ask" }
        return searchOpen ? "Find a show, or paste its link" : "Find a show"
    }

    private var asks: Bool {
        !showsPodcasts && !showsEmail && !showsVideos && Prompt.reads(query)
    }

    private var showsPodcasts: Bool {
        filters.contains(.podcasts)
    }

    private var showsVideos: Bool {
        filters.contains(.videos)
    }

    private func loadAlbums() async {
        albumsFailure = nil
        do {
            albums = try await connection.run(Operations.albums, Empty()).albums
        } catch where error.isCancellation {
        } catch {
            albumsFailure = error.localizedDescription
        }
    }

    private var order: String? {
        oldest ? "oldest" : nil
    }

    private var typesWanted: [String]? {
        if let shownType { return [shownType] }
        let everyday = kinds.map(\.type).filter { ![Kind.tag, Kind.mime].contains(Kind(type: $0)) }
        return everyday.isEmpty ? nil : everyday
    }

    private var filtersOn: Int {
        filters.count + (oldest ? 1 : 0)
    }

    private var sliceWanted: Operations.SliceVariables? {
        Operations.SliceVariables(kinds: scope, within: within,
                                  analysis: analysis, resourceId: folder?.id)
    }

    private var counted: [CategoryCards.Card] {
        CategoryCards.cards(todos: todos, albums: albums?.count, videos: videos, podcasts: podcasts, families: familyCounts, kinds: kinds)
    }

    private var settled: [CategoryCards.Card]? {
        videosAsked && countsAsked ? counted : nil
    }

    private var categories: [CategoryCards.Card] {
        if let settled { return settled }
        let kept = keptCards ?? CategoryCards.kept(for: connection.origin)
        return kept.isEmpty ? counted : kept
    }

    private var filterForm: FilterForm {
        FilterForm(cards: categories, folders: folders, filters: $filters, oldest: $oldest, grid: Binding(get: { grid }, set: { show(asGrid: $0) }), pick: pick)
    }

    private func show(asGrid chosen: Bool) {
        grid = chosen
        let value = Setting.catalogView(grid: chosen)
        Task { _ = try? await connection.run(Operations.setSetting, .init(key: Setting.catalogView, value: value)) }
    }

    private func followView() async {
        let before = grid
        guard let settings = try? await connection.run(Operations.settings, Empty()).settings,
              let kept = settings.first(where: { $0.key == Setting.catalogView })?.showsGrid,
              grid == before else { return }
        grid = kept
    }

    private var featured: [CategoryCards.Card] { categories.filter(\.featured) }

    private func go(_ filter: Filter) {
        query = ""
        filters = [filter]
    }

    private func turn(_ filter: Filter) {
        if filter == .browser {
            browseNext = true
            return
        }
        if filters.contains(filter) { filters.removeAll { $0 == filter } } else { go(filter) }
    }

    private func see(_ place: AddPlace) {
        searchOpen = false

        switch place {
        case .asks: showingAsks = true
        case .recordings: showingRecordings = true
        case .todos: go(.todos)
        case .photos: go(.family(keys: ["image"], name: Family.named("image")))
        case .documents: go(.family(keys: CategoryCards.documents, name: place.name))
        case .files: go(.kind(type: Kind.file.rawValue, name: place.name))
        case .notes: go(.kind(type: Kind.note.rawValue, name: place.name))
        case .links: go(.kind(type: Kind.address.rawValue, name: place.name))
        case .resources: visiting = .resources
        }
    }

    private func pick(_ filter: Filter) {
        filters.removeAll { $0.group == filter.group || $0 == .todos || $0 == .music || $0 == .videos || $0 == .podcasts }
        filters.append(filter)
    }

    private var answered: Bool { loadedFor == narrowed }

    private var unnarrowed: Bool {
        filters.isEmpty && !oldest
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
        } else if rows.isEmpty ? loading || !answered : loading && !query.isEmpty {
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
            if query.isEmpty && unnarrowed {
                ContentUnavailableView("Nothing in xixo yet", systemImage: "tray",
                                       description: Text("Tap the plus button to add a note, a photo, or a file."))
            } else if query.isEmpty {
                ContentUnavailableView("Nothing matches", systemImage: "line.3.horizontal.decrease",
                                       description: Text("Change or clear the filters."))
                    .allowsHitTesting(false)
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
        return query.isEmpty && !facets ? Day.group(rows, sent: scope == ["email"]) : [Day(id: .distantPast, title: nil, rows: rows)]
    }

    private var list: some View {
        List {
            if let failure, !rows.isEmpty {
                failed(failure)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }

            if !query.isEmpty && !asks {
                askInstead
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
            #if os(iOS)
            if query.isEmpty && !searchOpen { phoneSync }
            #endif

            ForEach(days) { day in
                Section {
                    if let title = day.title {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 18, leading: 16, bottom: 2, trailing: 16))
                    }
                    ForEach(day.rows) { row in
                        NavigationLink(value: row.id) {
                            RowCell(row: row, connection: connection)
                        }
                        .contextMenu { actions(for: row) }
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
                if let failure, !rows.isEmpty {
                    failed(failure).padding(.horizontal)
                }

                if !query.isEmpty && !asks {
                    askInstead.padding(.horizontal)
                }
                #if os(iOS)
                if query.isEmpty && !searchOpen {
                    phoneSync.padding(.horizontal)
                }
                #endif
            }
            .padding(.vertical, 4)

            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(days) { day in
                    if let title = day.title { DayHeader(title: title) }
                    ForEach(Stretch.of(day.rows)) { stretch in
                        if stretch.mail {
                            ForEach(stretch.rows) { row in
                                NavigationLink(value: row.id) {
                                    RowCell(row: row, connection: connection)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu { actions(for: row) }
                                Divider().padding(.leading, 16)
                            }
                        } else {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                                ForEach(stretch.rows) { row in
                                    NavigationLink(value: row.id) {
                                        Tile(row: row, connection: connection)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { actions(for: row) }
                                }
                            }
                        }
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

    private func showSaved() {
        guard rows.isEmpty, query.isEmpty, unnarrowed, let saved = CatalogCache.saved(for: connection.origin) else { return }

        rows = saved.rows
        total = saved.total
    }

    private func load() async {
        let wanted = narrowed
        loading = true
        failure = nil
        defer { loading = false }

        showSaved()

        Trace.log("catalog load start \(narrowed) cached=\(rows.count)")
        let began = Date.now
        defer { Trace.log("catalog load end after \(Date.now.timeIntervalSince(began))s rows=\(rows.count) failure=\(failure ?? "")") }
        do {
            if query.isEmpty {
                let result = try await connection.run(oldest ? Operations.catalogOrdered : Operations.catalog,
                                                      .init(types: typesWanted, slice: sliceWanted, order: order))
                Trace.log("catalog answered \(result.feeds.nodes.count) of \(result.feeds.total)")
                tenant = result.tenant ?? tenant
                show(result.feeds, appending: false)
                if unnarrowed { CatalogCache.save(rows, total: total, origin: connection.origin) }
            } else {
                let result = try await connection.run(Operations.search, .init(query: query, types: typesWanted, slice: sliceWanted))
                show(result.search, appending: false)
            }
            loadedFor = wanted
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
                show(try await connection.run(oldest ? Operations.catalogOrdered : Operations.catalog,
                                              .init(types: typesWanted, slice: sliceWanted, order: order, after: after)).feeds,
                     appending: true)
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

private struct Stretch: Identifiable {
    let mail: Bool
    let rows: [Row]

    var id: String { rows.first?.id ?? "" }

    static func of(_ rows: [Row]) -> [Stretch] {
        [Stretch(mail: false, rows: rows.filter { $0.email == nil }), Stretch(mail: true, rows: rows.filter { $0.email != nil })]
            .filter { !$0.rows.isEmpty }
    }
}
