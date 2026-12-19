import SwiftUI
import XixoKit

enum Filter: Identifiable, Hashable {
    case todos
    case music
    case podcasts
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
        case .music: "music"
        case .podcasts: "podcasts"
        case .kind(let type, _): "kind:\(type)"
        case .family(let keys, _): "family:\(keys.joined(separator: ","))"
        case .within(let key): "within:\(key)"
        case .analysis(let key): "analysis:\(key)"
        case .folder(let place): "folder:\(place.id)"
        }
    }

    var group: Int {
        switch self {
        case .todos, .music, .podcasts, .kind, .family: 0
        case .within: 1
        case .folder: 2
        case .analysis: 3
        }
    }

    var name: String {
        switch self {
        case .todos: "To do"
        case .music: "Music"
        case .podcasts: "Podcasts"
        case .kind(_, let name), .family(_, let name): name
        case .within(let key): Self.spans.first { $0.key == key }?.name ?? key
        case .analysis(let key): Self.states.first { $0.key == key }?.name ?? key
        case .folder(let place): place.shown
        }
    }

    var symbol: String {
        switch self {
        case .todos: "checklist"
        case .music: "music.note"
        case .podcasts: "mic"
        case .kind, .family: "square.grid.2x2"
        case .within: "calendar"
        case .analysis: "sparkles"
        case .folder: "folder"
        }
    }
}

struct FilterSheet: View {
    let cards: [CategoryCards.Card]
    let folders: [Place]
    @Binding var filters: [Filter]
    @Binding var oldest: Bool
    let pick: (Filter) -> Void
    let go: (Filter) -> Void

    @Environment(\.dismiss) private var dismiss

    private var featured: [CategoryCards.Card] { cards.filter(\.featured) }

    private var active: Bool {
        !filters.isEmpty || oldest
    }

    private func has(_ group: Int) -> Bool {
        filters.contains { $0.group == group }
    }

    private func drop(_ group: Int) {
        filters.removeAll { $0.group == group }
    }

    private func chosen(_ group: Int, among options: [Filter]) -> Binding<String> {
        Binding {
            filters.first { $0.group == group }?.id ?? ""
        } set: { id in
            if let filter = options.first(where: { $0.id == id }) { pick(filter) } else { drop(group) }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !featured.isEmpty {
                    Section {
                        HStack(spacing: 10) {
                            ForEach(featured) { card in
                                Button {
                                    go(card.filter)
                                    dismiss()
                                } label: {
                                    FeaturedTile(card: card, on: filters.contains(card.filter))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                Section("Show") {
                    row("Everything", symbol: "square.grid.2x2", count: nil, on: !has(0)) { drop(0) }
                    ForEach(cards.filter { $0.main && !$0.featured }) { card in
                        row(card.name, symbol: card.symbol, count: card.count, on: filters.contains(card.filter)) {
                            pick(card.filter)
                        }
                    }
                }

                if cards.contains(where: { !$0.main }) {
                    Section("More kinds") {
                        ForEach(cards.filter { !$0.main }) { card in
                            row(card.name, symbol: card.symbol, count: card.count, on: filters.contains(card.filter)) {
                                pick(card.filter)
                            }
                        }
                    }
                }

                Section {
                    Picker(selection: $oldest) {
                        Text("Newest first").tag(false)
                        Text("Oldest first").tag(true)
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }

                    Picker(selection: chosen(1, among: Filter.spans.map { .within($0.key) })) {
                        Text("Any time").tag("")
                        ForEach(Filter.spans, id: \.key) { Text($0.name).tag(Filter.within($0.key).id) }
                    } label: {
                        Label("Added", systemImage: "calendar")
                    }

                    if !folders.isEmpty {
                        Picker(selection: chosen(2, among: folders.map { .folder($0) })) {
                            Text("Every folder").tag("")
                            ForEach(folders) { Text($0.shown).tag(Filter.folder($0).id) }
                        } label: {
                            Label("Folder", systemImage: "folder")
                        }
                    }

                    Picker(selection: chosen(3, among: Filter.states.map { .analysis($0.key) })) {
                        Text("Any analysis").tag("")
                        ForEach(Filter.states, id: \.key) { Text($0.name).tag(Filter.analysis($0.key).id) }
                    } label: {
                        Label("Analysis", systemImage: "sparkles")
                    }
                }
                .pickerStyle(.menu)
            }
            .navigationTitle("Filters")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") {
                        filters = []
                        oldest = false
                    }
                    .disabled(!active)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
        }
        .tint(.primary)
    }

    private func row(_ name: String, symbol: String, count: Int?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(name, systemImage: symbol)
                Spacer()
                if let count {
                    Text(Counts.short(count))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .opacity(on ? 1 : 0)
                    .accessibilityHidden(!on)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct FeaturedTile: View {
    let card: CategoryCards.Card
    let on: Bool

    private static var card: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: card.symbol)
                .font(.title2.weight(.medium))
                .frame(height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(card.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Text(card.count.map(Counts.short) ?? " ")
                    .font(.subheadline.monospacedDigit())
                    .opacity(0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .foregroundStyle(on ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
        .background(on ? Color.primary : Self.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct FilterButton: View {
    let count: Int
    let open: () -> Void

    var body: some View {
        if count > 0, #available(iOS 26, macOS 26, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: open) {
            HStack(spacing: 4) {
                Image(systemName: "line.3.horizontal.decrease")
                if count > 0 {
                    Text("\(count)")
                        .monospacedDigit()
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(.primary)
        .accessibilityLabel(count > 0 ? "Filters, \(count) on" : "Filters")
    }
}

struct HomeBar<Account: View, Filters: View, Add: View>: ViewModifier {
    let account: Account
    let filters: Filters
    let add: Add

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            content
                .toolbar(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .bottomBar) { account }
                    ToolbarItem(placement: .bottomBar) { filters }
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) { add }
                }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { account }
                ToolbarItem(placement: .primaryAction) { filters }
                ToolbarItem(placement: .primaryAction) { add }
            }
        }
        #else
        content.toolbar {
            ToolbarItem(placement: .navigation) { account }
            ToolbarItem(placement: .automatic) { filters }
            ToolbarItem(placement: .primaryAction) { add }
        }
        #endif
    }
}
