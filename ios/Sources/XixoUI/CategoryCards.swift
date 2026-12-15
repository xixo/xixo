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
        var alert = false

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
        var overdue = false
    }

    let cards: [Card]
    let selected: Card.Opens?
    let tapped: (Card.Opens) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(cards) { card in
                    Button { tapped(card.opens) } label: { face(card) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(card.name), \(card.count)")
                        .accessibilityAddTraits(selected == card.opens ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }

    private func face(_ card: Card) -> some View {
        let chosen = selected == card.opens

        return VStack(alignment: .leading, spacing: 2) {
            Text(Counts.short(card.count))
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(card.alert ? AnyShapeStyle(Color.red) : chosen ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
            Text(card.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(chosen ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minWidth: 64, alignment: .leading)
        .background(chosen ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.quaternary.opacity(0.6)),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    static func todos(_ connection: Connection) async -> Todos? {
        guard let lists = try? await connection.run(Operations.todoLists, Empty()).todoLists else { return nil }

        return Todos(open: lists.reduce(0) { $0 + $1.openCount },
                     overdue: lists.contains { list in list.todos.contains { $0.overdue() } })
    }

    static func cards(todos: Todos?, families: [Operations.SliceCount], kinds: [Operations.TypesResult.Count]) -> [Card] {
        let named: [Kind: String] = [.note: "Notes", .address: "Links", .tag: "Tags"]
        let rest = families.map { Card(opens: .family($0.key), name: Family.named($0.key), count: $0.count) } +
            kinds.compactMap { counted in
                named[Kind(type: counted.type)].flatMap { name in
                    counted.count > 0 ? Card(opens: .kind(counted.type), name: name, count: counted.count) : nil
                }
            }
        let first = todos.map { [Card(opens: .todos, name: "To do", count: $0.open, alert: $0.overdue)] } ?? []

        return first + rest.sorted { $0.count > $1.count }
    }
}
