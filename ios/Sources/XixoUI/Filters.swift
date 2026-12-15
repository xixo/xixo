import SwiftUI
import XixoKit

enum Filter: Identifiable, Hashable {
    case todos
    case kind(type: String, name: String)
    case family(keys: [String], name: String)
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
        case .family(let keys, _): "family:\(keys.joined(separator: ","))"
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

    private func chosen(_ group: Int) -> Binding<String> {
        Binding {
            filters.first { $0.group == group }?.id ?? ""
        } set: { id in
            if id.isEmpty { drop(group) } else if let filter = options(group).first(where: { $0.id == id }) { pick(filter) }
        }
    }

    private func options(_ group: Int) -> [Filter] {
        switch group {
        case 0: cards.map(\.filter)
        case 1: Filter.spans.map { .within($0.key) }
        case 2: folders.map { .folder($0) }
        default: Filter.states.map { .analysis($0.key) }
        }
    }

    var body: some View {
        Menu {
            Picker("Show", selection: chosen(0)) {
                Label("Everything", systemImage: "square.grid.2x2").tag("")
                ForEach(cards.filter(\.main)) { card in
                    Label(card.name, systemImage: card.symbol).tag(card.filter.id)
                }
            }
            .pickerStyle(.inline)

            if cards.contains(where: { !$0.main }) {
                Menu {
                    Picker("More kinds", selection: chosen(0)) {
                        ForEach(cards.filter { !$0.main }) { card in
                            Label(card.name, systemImage: card.symbol).tag(card.filter.id)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("More kinds", systemImage: "ellipsis.circle")
                }
            }

            Section {
                Menu {
                    Picker("Sort", selection: $oldest) {
                        Text("Newest first").tag(false)
                        Text("Oldest first").tag(true)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }

                submenu("Added", symbol: "calendar", group: 1, none: "Any time")
                if !folders.isEmpty {
                    submenu("Folder", symbol: "folder", group: 2, none: "Every folder")
                }
                submenu("Analysis", symbol: "sparkles", group: 3, none: "Any analysis")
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

    private func submenu(_ title: String, symbol: String, group: Int, none: String) -> some View {
        Menu {
            Picker(title, selection: chosen(group)) {
                Text(none).tag("")
                ForEach(options(group)) { filter in
                    Text(filter.name).tag(filter.id)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(title, systemImage: symbol)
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
