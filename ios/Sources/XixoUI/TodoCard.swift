import SwiftUI
import XixoKit

struct TodoCard: View {
    struct Summary: Equatable {
        struct List: Equatable, Identifiable {
            let id: String
            let title: String
            let open: Int
            let overdue: Bool
        }

        var lists: [List] = []

        var shown: Bool { !lists.isEmpty }
    }

    let summary: Summary
    let open: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(summary.lists) { list in
                    Button(action: open) { card(list) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(list.title), \(list.open) open")
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }

    private func card(_ list: Summary.List) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(list.open)")
                .font(.title.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(list.overdue ? AnyShapeStyle(Color.red) : list.open == 0 ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            Text(list.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minWidth: 96, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    static func load(_ connection: Connection) async -> Summary? {
        guard let lists = try? await connection.run(Operations.todoLists, Empty()).todoLists else { return nil }

        let cards = lists.map { list in
            Summary.List(id: list.id, title: list.title, open: list.openCount,
                         overdue: list.todos.contains { $0.overdue() })
        }
        return Summary(lists: cards)
    }
}
