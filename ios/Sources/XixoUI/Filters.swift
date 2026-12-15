import SwiftUI
import XixoKit

enum Filter: Identifiable, Hashable {
    case todos
    case kind(type: String, name: String)
    case family(key: String, name: String)
    case within(String)
    case analysis(String)
    case folder(Place)

    static let spans: [(key: String, name: String)] = [
        ("day", "Today"), ("week", "This week"), ("month", "This month"), ("year", "This year"),
    ]
    static let states: [(key: String, name: String)] = [
        ("analyzed", "Analyzed"), ("waiting", "Waiting"), ("parked", "Parked"), ("failed", "Failed"),
    ]

    var id: String {
        switch self {
        case .todos: "todos"
        case .kind(let type, _): "kind:\(type)"
        case .family(let key, _): "family:\(key)"
        case .within(let key): "within:\(key)"
        case .analysis(let key): "analysis:\(key)"
        case .folder(let place): "folder:\(place.id)"
        }
    }

    var group: Int {
        switch self {
        case .todos, .kind, .family: 0
        case .within: 1
        case .folder: 2
        case .analysis: 3
        }
    }

    var name: String {
        switch self {
        case .todos: "To do"
        case .kind(_, let name), .family(_, let name): name
        case .within(let key): Self.spans.first { $0.key == key }?.name ?? key
        case .analysis(let key): Self.states.first { $0.key == key }?.name ?? key
        case .folder(let place): place.shown
        }
    }

    var symbol: String {
        switch self {
        case .todos: "checklist"
        case .kind, .family: "square.grid.2x2"
        case .within: "calendar"
        case .analysis: "sparkles"
        case .folder: "folder"
        }
    }
}

struct FilterMenu: View {
    let cards: [CategoryCards.Card]
    let folders: [Place]
    let filters: [Filter]
    @Binding var oldest: Bool
    let pick: (Filter) -> Void
    let drop: (Int) -> Void
    let clear: () -> Void

    private var active: Bool {
        !filters.isEmpty || oldest
    }

    private func has(_ group: Int) -> Bool {
        filters.contains { $0.group == group }
    }

    private func current(_ group: Int) -> String? {
        filters.first { $0.group == group }?.name
    }

    var body: some View {
        Menu {
            Section("Show") {
                choice("Everything", on: !has(0)) { drop(0) }
                ForEach(cards) { card in
                    choice(card.name, detail: Counts.short(card.count), on: filters.contains(card.filter)) {
                        pick(card.filter)
                    }
                }
            }

            Section {
                Menu {
                    Picker("Sort", selection: $oldest) {
                        Text("Newest first").tag(false)
                        Text("Oldest first").tag(true)
                    }
                } label: {
                    Text("Sort")
                    Text(oldest ? "Oldest first" : "Newest first")
                }

                Menu {
                    choice("Any time", on: !has(1)) { drop(1) }
                    ForEach(Filter.spans, id: \.key) { span in
                        choice(span.name, on: filters.contains(.within(span.key))) { pick(.within(span.key)) }
                    }
                } label: {
                    Text("Added")
                    Text(current(1) ?? "Any time")
                }

                if !folders.isEmpty {
                    Menu {
                        choice("Every folder", on: !has(2)) { drop(2) }
                        ForEach(folders) { folder in
                            choice(folder.shown, on: filters.contains(.folder(folder))) { pick(.folder(folder)) }
                        }
                    } label: {
                        Text("Folder")
                        Text(current(2) ?? "Every folder")
                    }
                }

                Menu {
                    choice("Any analysis", on: !has(3)) { drop(3) }
                    ForEach(Filter.states, id: \.key) { state in
                        choice(state.name, on: filters.contains(.analysis(state.key))) { pick(.analysis(state.key)) }
                    }
                } label: {
                    Text("Analysis")
                    Text(current(3) ?? "Any analysis")
                }
            }

            if active {
                Section {
                    Button("Clear filters", systemImage: "xmark", action: clear)
                }
            }
        } label: {
            Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .menuOrder(.fixed)
        .tint(.primary)
        .accessibilityLabel(active ? "Filters, on" : "Filters")
    }

    private func choice(_ name: String, detail: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if on { Label(name, systemImage: "checkmark") } else { Text(name) }
            if let detail { Text(detail) }
        }
    }
}

struct FilterBeside<Filters: View>: ViewModifier {
    let filters: Filters

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            content.toolbar {
                ToolbarItem(placement: .bottomBar) { filters }
                ToolbarSpacer(.fixed, placement: .bottomBar)
                DefaultToolbarItem(kind: .search, placement: .bottomBar)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) { filters }
            }
        }
        #else
        content.toolbar {
            ToolbarItem(placement: .automatic) { filters }
        }
        #endif
    }
}
