import SwiftUI
import XixoKit

struct CategoryCards: View {
    struct Card: Identifiable, Equatable {
        enum Opens: Equatable {
            case todos
            case family(String)
            case kind(String)
        }

        let opens: Opens
        let name: String
        let count: Int

        var id: String {
            switch opens {
            case .todos: "todos"
            case .family(let key): "family:\(key)"
            case .kind(let type): "kind:\(type)"
            }
        }
    }

    struct Todos: Equatable {
        var open = 0
    }

    let cards: [Card]
    let selected: Card.Opens?
    let tapped: (Card.Opens) -> Void

    @AppStorage("starredCards") private var starredStored = ""
    @Environment(\.colorScheme) private var scheme

    private var inverted: ColorScheme { scheme == .dark ? .light : .dark }

    private var starred: [String] {
        starredStored.split(separator: "\n").map(String.init)
    }

    private var ordered: [Card] {
        let stars = starred
        let first = stars.compactMap { id in cards.first { $0.id == id } }
        return first + cards.filter { !stars.contains($0.id) }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ordered) { card in
                    let isStarred = starred.contains(card.id)

                    face(card, starred: isStarred)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onLongPressGesture(minimumDuration: 0.4) { star(card, on: !isStarred) }
                        .onTapGesture { tapped(card.opens) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(card.name), \(card.count)\(isStarred ? ", starred" : "")")
                        .accessibilityAddTraits(selected == card.opens ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { tapped(card.opens) }
                        .accessibilityAction(named: isStarred ? "Unstar" : "Star") { star(card, on: !isStarred) }
                }
            }
            .padding(.horizontal, 16)
            .animation(.snappy, value: starredStored)
            .sensoryFeedback(.impact, trigger: starredStored)
        }
        .scrollClipDisabled()
    }

    private func star(_ card: Card, on: Bool) {
        var held = starred.filter { $0 != card.id }
        if on { held.append(card.id) }
        starredStored = held.joined(separator: "\n")
    }

    private func face(_ card: Card, starred: Bool) -> some View {
        let chosen = selected == card.opens

        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(Counts.short(card.count))
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                if starred {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Text(card.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .foregroundStyle(.primary)
        .environment(\.colorScheme, chosen ? inverted : scheme)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minWidth: 64, alignment: .leading)
        .background(chosen ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6)),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    static func todos(_ connection: Connection) async -> Todos? {
        guard let lists = try? await connection.run(Operations.todoLists, Empty()).todoLists else { return nil }

        return Todos(open: lists.reduce(0) { $0 + $1.openCount })
    }

    static func cards(todos: Todos?, families: [Operations.SliceCount], kinds: [Operations.TypesResult.Count]) -> [Card] {
        let named: [Kind: String] = [.note: "Notes", .address: "Links", .tag: "Tags"]
        let rest = families.map { Card(opens: .family($0.key), name: Family.named($0.key), count: $0.count) } +
            kinds.compactMap { counted in
                named[Kind(type: counted.type)].flatMap { name in
                    counted.count > 0 ? Card(opens: .kind(counted.type), name: name, count: counted.count) : nil
                }
            }
        let first = todos.map { [Card(opens: .todos, name: "To do", count: $0.open)] } ?? []

        return first + rest.sorted { $0.count > $1.count }
    }
}
