import SwiftUI
import XixoKit

struct TodoCard: View {
    struct Summary: Equatable {
        var next: [Todo] = []
        var count = 0
    }

    let summary: Summary
    let open: () -> Void

    static let shown = 3

    private var next: [Todo] { summary.next }
    private var count: Int { summary.count }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("To do").font(.headline)
                    Spacer()
                    Text(count == 1 ? "1 open" : "\(count) open")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                ForEach(next) { todo in
                    HStack(spacing: 10) {
                        Image(systemName: "circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(todo.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let due = todo.due {
                            Text(due, format: .dateTime.month(.abbreviated).day())
                                .font(.footnote)
                                .foregroundStyle(todo.overdue() ? .red : .secondary)
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count == 1 ? "To do, 1 open" : "To do, \(count) open")
    }

    static func load(_ connection: Connection) async -> Summary? {
        guard let lists = try? await connection.run(Operations.todoLists, Empty()).todoLists else { return nil }
        let open = lists.flatMap { list in list.todos.filter { !$0.done } }
        let next = Array(open.enumerated().sorted { first, second in
            switch (first.element.due, second.element.due) {
            case let (one?, other?): one < other
            case (.some, nil): true
            case (nil, .some): false
            default: first.offset < second.offset
            }
        }.map(\.element).prefix(shown))
        return Summary(next: next, count: lists.reduce(0) { $0 + $1.openCount })
    }
}
