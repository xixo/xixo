import SwiftUI
import XixoKit

enum Filter: Identifiable, Hashable {
    case todos
    case music
    case videos
    case podcasts
    case browser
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
        case .videos: "videos"
        case .podcasts: "podcasts"
        case .browser: "browser"
        case .kind(let type, _): "kind:\(type)"
        case .family(let keys, _): "family:\(keys.joined(separator: ","))"
        case .within(let key): "within:\(key)"
        case .analysis(let key): "analysis:\(key)"
        case .folder(let place): "folder:\(place.id)"
        }
    }

    var group: Int {
        switch self {
        case .todos, .music, .videos, .podcasts, .browser, .kind, .family: 0
        case .within: 1
        case .folder: 2
        case .analysis: 3
        }
    }

    var name: String {
        switch self {
        case .todos: "To do"
        case .music: "Music"
        case .videos: "Watch"
        case .podcasts: "Podcasts"
        case .browser: "Browser"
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
        case .videos: "film"
        case .podcasts: "mic"
        case .browser: "safari"
        case .kind, .family: "square.grid.2x2"
        case .within: "calendar"
        case .analysis: "sparkles"
        case .folder: "folder"
        }
    }
}

struct FilterForm: View {
    let cards: [CategoryCards.Card]
    let folders: [Place]
    @Binding var filters: [Filter]
    @Binding var oldest: Bool
    @Binding var grid: Bool
    let pick: (Filter) -> Void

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

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            choice("Sort", symbol: "arrow.up.arrow.down", shown: oldest ? "Oldest first" : "Newest first", on: oldest) {
                Picker("Sort", selection: $oldest) {
                    Text("Newest first").tag(false)
                    Text("Oldest first").tag(true)
                }
            }

            choice("Added", symbol: "calendar", shown: named(1) ?? "Any time", on: has(1)) {
                Picker("Added", selection: chosen(1, among: Filter.spans.map { .within($0.key) })) {
                    Text("Any time").tag("")
                    ForEach(Filter.spans, id: \.key) { Text($0.name).tag(Filter.within($0.key).id) }
                }
            }

            if !folders.isEmpty {
                choice("Folder", symbol: "folder", shown: named(2) ?? "Every folder", on: has(2)) {
                    Picker("Folder", selection: chosen(2, among: folders.map { .folder($0) })) {
                        Text("Every folder").tag("")
                        ForEach(folders) { Text($0.shown).tag(Filter.folder($0).id) }
                    }
                }
            }

            choice("Analysis", symbol: "sparkles", shown: named(3) ?? "Any analysis", on: has(3)) {
                Picker("Analysis", selection: chosen(3, among: Filter.states.map { .analysis($0.key) })) {
                    Text("Any analysis").tag("")
                    ForEach(Filter.states, id: \.key) { Text($0.name).tag(Filter.analysis($0.key).id) }
                }
            }

            choice("Show items as", symbol: grid ? "square.grid.3x3" : "list.bullet", shown: grid ? "Grid" : "List", on: false) {
                Picker("Show items as", selection: $grid) {
                    Label("List", systemImage: "list.bullet").tag(false)
                    Label("Grid", systemImage: "square.grid.3x3").tag(true)
                }
            }

            if active {
                Button {
                    filters = []
                    oldest = false
                } label: {
                    pill("Reset", symbol: "arrow.counterclockwise", on: false, opens: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func named(_ group: Int) -> String? {
        filters.first { $0.group == group }?.name
    }

    private func choice(_ name: String, symbol: String, shown: String, on: Bool, @ViewBuilder options: () -> some View) -> some View {
        Menu {
            options()
        } label: {
            pill(shown, symbol: symbol, on: on, opens: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(shown)
    }

    private func pill(_ shown: String, symbol: String, on: Bool, opens: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: 22)
            Text(shown)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if opens {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .opacity(0.5)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .foregroundStyle(on ? Color.white : Color.primary)
        .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary.opacity(0.6)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct HomeBar<Front: View, Add: View>: ViewModifier {
    let front: Front
    let play: () -> Void
    let add: Add

    private let music = Music.shared

    private var playing: Bool { music.track != nil && music.failure == nil }

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            content
                .toolbar(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .bottomBar) { front }
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    if playing { ToolbarItem(placement: .bottomBar) { PlayerKey(music: music, open: play) } }
                    ToolbarItem(placement: .bottomBar) { add }
                }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { front }
                if playing { ToolbarItem(placement: .primaryAction) { PlayerKey(music: music, open: play) } }
                ToolbarItem(placement: .primaryAction) { add }
            }
        }
        #else
        content.toolbar {
            ToolbarItem(placement: .navigation) { front }
            if playing { ToolbarItem(placement: .primaryAction) { PlayerKey(music: music, size: 24, corner: 6, open: play) } }
            ToolbarItem(placement: .primaryAction) { add }
        }
        #endif
    }
}
