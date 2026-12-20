import SwiftUI
import XixoKit

struct Flow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return arrange(subviews, within: width).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = arrange(subviews, within: bounds.width)
        for (subview, origin) in zip(subviews, placed.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, within width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var line: CGFloat = 0
        var widest: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }

        return (CGSize(width: widest, height: y + line), origins)
    }
}

struct TagChips: View {
    let tags: [Row]
    let open: (Row) -> Void
    let add: () -> Void
    let remove: (Row) -> Void

    var body: some View {
        Flow {
            ForEach(tags) { tag in
                Menu {
                    Button(role: .destructive) { remove(tag) } label: {
                        Label("Remove “\(tag.shown)”", systemImage: "minus.circle")
                    }
                } label: {
                    Label(tag.shown, systemImage: "tag")
                        .labelStyle(Chip())
                } primaryAction: {
                    open(tag)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityHint("Opens everything with this tag. Touch and hold to remove it.")
            }

            Button(action: add) {
                Label("Add tag", systemImage: "plus")
                    .labelStyle(Chip(dashed: true))
            }
            .buttonStyle(.plain)
        }
    }
}

private struct Chip: LabelStyle {
    var dashed = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
        .font(.subheadline)
        .foregroundStyle(dashed ? .secondary : .primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            if dashed {
                Capsule().strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            } else {
                Capsule().fill(.quaternary)
            }
        }
        .contentShape(Capsule())
    }
}

struct TagPicker: View {
    let connection: Connection
    let already: [String]
    let picked: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var known: [Operations.TagCount] = []
    @FocusState private var focused: Bool

    private var typed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var taken: Set<String> {
        Set(already.map { $0.lowercased() })
    }

    private var matches: [Operations.TagCount] {
        let open = known.filter { !taken.contains($0.shown.lowercased()) && !taken.contains($0.key.lowercased()) }
        guard !typed.isEmpty else { return open }
        return open.filter { $0.shown.localizedCaseInsensitiveContains(typed) }
    }

    private var isNew: Bool {
        !typed.isEmpty && !known.contains { $0.shown.caseInsensitiveCompare(typed) == .orderedSame || $0.key.caseInsensitiveCompare(typed) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Tag name", text: $name)
                        .plainTyping()
                        .focused($focused)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onSubmit { if !typed.isEmpty { choose(typed) } }
                }

                if isNew {
                    Section {
                        Button { choose(typed) } label: {
                            Label("Make “\(typed)”", systemImage: "plus")
                        }
                    }
                }

                if !matches.isEmpty {
                    Section(typed.isEmpty ? "Your tags" : "Matching tags") {
                        ForEach(matches) { tag in
                            Button { choose(tag.shown) } label: {
                                HStack {
                                    Label(tag.shown, systemImage: "tag")
                                    Spacer()
                                    Text(Counts.short(tag.connectedCount))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Add tag")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                focused = true
                known = (try? await connection.run(Operations.tags, Empty()).all) ?? []
            }
        }
        .tint(.primary)
    }

    private func choose(_ tag: String) {
        picked(tag)
        dismiss()
    }
}

struct TagsList: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var tags: [Operations.TagCount]?
    @State private var failure: String?

    var body: some View {
        Group {
            if let tags, !tags.isEmpty {
                ForEach(tags) { tag in
                    NavigationLink(value: tag.id) {
                        HStack {
                            Label {
                                Text(tag.shown)
                            } icon: {
                                Image(systemName: "tag").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Counts.short(tag.connectedCount))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            } else if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else if tags != nil {
                ContentUnavailableView("No tags yet", systemImage: "tag",
                                       description: Text("Open an item and choose Add tag."))
                    .listRowSeparator(.hidden)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            tags = try await connection.run(Operations.tags, Empty()).used
        } catch where error.isCancellation {
        } catch {
            failure = store.failed(error)
        }
    }
}

struct TagView: View {
    let tag: Feed
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var rows: [Row] = []
    @State private var page: Page?
    @State private var failure: String?
    @State private var loading = false

    var body: some View {
        List {
            Section {
                ForEach(rows) { row in
                    NavigationLink(value: row.id) {
                        RowCell(row: row, connection: connection)
                    }
                    .swipeActions {
                        Button(role: .destructive) { Task { await untag(row) } } label: {
                            Label("Remove tag", systemImage: "minus.circle")
                        }
                    }
                }

                if let page, page.hasMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                        .task { await load(after: page.nextCursor) }
                }
            } header: {
                if let page, page.total > 0 {
                    Text(page.total == 1 ? "1 item" : "\(Counts.short(page.total)) items")
                }
            }

            if let failure {
                Text(failure).foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .navigationTitle(tag.shown)
        .inlineTitle()
        .overlay {
            if rows.isEmpty, failure == nil {
                if page == nil {
                    ProgressView()
                } else {
                    ContentUnavailableView("Nothing has this tag", systemImage: "tag")
                }
            }
        }
        .refreshable { await load(after: nil) }
        .task { await load(after: nil) }
    }

    private func load(after: String?) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }

        do {
            let found = try await connection.run(Operations.connected, .init(connectedTo: tag.id, after: after)).feeds
            rows = after == nil ? found.nodes : rows + found.nodes
            page = found
            failure = nil
        } catch where error.isCancellation {
        } catch {
            failure = store.failed(error)
        }
    }

    private func untag(_ row: Row) async {
        do {
            _ = try await connection.run(Operations.tag, .init(ids: [row.id], tag: tag.key, tagged: false))
            rows.removeAll { $0.id == row.id }
        } catch {
            failure = store.failed(error)
        }
    }
}
