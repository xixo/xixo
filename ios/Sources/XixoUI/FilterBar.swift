import SwiftUI
import XixoKit

enum SearchToken: Identifiable, Hashable {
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

struct FilterBar: View {
    let tokens: [SearchToken]
    let folders: [Place]
    @Binding var oldest: Bool
    let sorting: Bool
    let pick: (SearchToken) -> Void

    @Environment(\.colorScheme) private var scheme

    private func has(_ group: Int) -> Bool {
        tokens.contains { $0.group == group }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if sorting {
                    Menu {
                        Picker("Sort", selection: $oldest) {
                            Text("Newest first").tag(false)
                            Text("Oldest first").tag(true)
                        }
                    } label: {
                        pill(oldest ? "Oldest first" : "Newest first", symbol: "arrow.up.arrow.down", on: oldest)
                    }
                }

                if !has(1) {
                    Menu {
                        ForEach(SearchToken.spans, id: \.key) { span in
                            Button(span.name) { pick(.within(span.key)) }
                        }
                    } label: {
                        pill("Added", symbol: "calendar", on: false)
                    }
                }

                if !has(2) && !folders.isEmpty {
                    Menu {
                        ForEach(folders) { folder in
                            Button(folder.shown) { pick(.folder(folder)) }
                        }
                    } label: {
                        pill("Folder", symbol: "folder", on: false)
                    }
                }

                if !has(3) {
                    Menu {
                        ForEach(SearchToken.states, id: \.key) { state in
                            Button(state.name) { pick(.analysis(state.key)) }
                        }
                    } label: {
                        pill("Analysis", symbol: "sparkles", on: false)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .tint(.primary)
    }

    private func pill(_ title: String, symbol: String, on: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.caption2.weight(.semibold))
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.primary)
        .environment(\.colorScheme, on ? (scheme == .dark ? .light : .dark) : scheme)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6)), in: Capsule())
    }
}
