import SwiftUI
import XixoKit

struct AsksView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var page = Page.empty
    @State private var rows: [Row] = []
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        List {
            ForEach(Day.group(rows)) { day in
                Section {
                    if let title = day.title {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 18, leading: 16, bottom: 2, trailing: 16))
                    }
                    ForEach(day.rows) { row in
                        NavigationLink {
                            AskView(connection: connection, thread: row.id)
                        } label: {
                            AskCell(row: row)
                        }
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { Task { await forget(row) } }
                        }
                    }
                }
            }

            if page.hasMore {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .listRowSeparator(.hidden)
                .task { await load(more: true) }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Asks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { store.section = .ask } label: { Label("Ask xixo", systemImage: "square.and.pencil") }
            }
        }
        .overlay { empty }
        .refreshable { await load() }
        .task { await load() }
        .onChange(of: store.section) { _, section in
            if section == .catalog { Task { await load() } }
        }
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
        } else if loading && rows.isEmpty {
            ProgressView()
        } else if rows.isEmpty {
            ContentUnavailableView {
                Label("No asks yet", systemImage: "sparkles")
            } description: {
                Text("The questions you ask xixo are kept here with their answers.")
            } actions: {
                Button("Ask xixo") { store.section = .ask }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func load(more: Bool = false) async {
        guard !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }

        do {
            let fetched = try await connection.run(Operations.asks, .init(after: more ? page.nextCursor : nil)).feeds
            page = fetched
            rows = more ? rows + fetched.nodes : fetched.nodes
        } catch where error.isCancellation {
        } catch {
            failure = store.failed(error)
        }
    }

    private func forget(_ row: Row) async {
        do {
            _ = try await connection.run(Operations.forget, .init(id: row.id))
            rows.removeAll { $0.id == row.id }
            AskHistory.save(AskHistory.load().filter { $0.id != row.id })
        } catch {
            failure = store.failed(error)
        }
    }
}

private struct AskCell: View {
    let row: Row

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.shown)
                .font(.body.weight(.medium))
                .lineLimit(2)
            if let summary = row.summary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
