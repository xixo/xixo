import SwiftUI
import XixoKit

struct ConnectedRoute: Hashable {
    let id: String
    let title: String
}

struct ConnectedView: View {
    let route: ConnectedRoute
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var rows: [Row] = []
    @State private var page = Page.empty
    @State private var failure: String?
    @State private var loading = false

    var body: some View {
        List {
            ForEach(rows) { row in
                NavigationLink(value: row.id) {
                    RowCell(row: row, connection: connection)
                }
            }

            if page.hasMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                    .task { await load(after: page.nextCursor) }
            }

            if let failure {
                Text(failure).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(route.title)
        .inlineTitle()
        .overlay {
            if rows.isEmpty, !loading, failure == nil {
                ContentUnavailableView("Nothing connected", systemImage: "link")
            }
        }
        .navigationDestination(for: String.self) { id in
            FeedView(id: id, connection: connection)
        }
        .task { await load(after: nil) }
    }

    private func load(after: String?) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }

        do {
            let found = try await connection.run(Operations.connected, .init(connectedTo: route.id, after: after)).feeds
            rows = after == nil ? found.nodes : rows + found.nodes
            page = found
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }
}
