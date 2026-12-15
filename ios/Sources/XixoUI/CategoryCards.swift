import SwiftUI
import XixoKit

enum CategoryCards {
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

        var filter: Filter {
            switch opens {
            case .todos: .todos
            case .family(let key): .family(key: key, name: name)
            case .kind(let type): .kind(type: type, name: name)
            }
        }
    }

    struct Todos: Equatable {
        var open = 0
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
