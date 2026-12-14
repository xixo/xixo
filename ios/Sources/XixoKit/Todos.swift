import Foundation

public struct Todo: Codable, Identifiable, Hashable, Sendable {
    public struct Source: Codable, Hashable, Sendable {
        public let id: String
        public let title: String?
        public let key: String

        public var shown: String { title ?? key }
    }

    public let id: String
    public var text: String
    public var dueOn: String?
    public var done: Bool
    public let madeBy: String
    public let listId: String
    public let source: Source?

    public var due: Date? { dueOn.flatMap(Todo.day.date(from:)) }

    public var foundByXixo: Bool { madeBy == "xixo" }

    public func overdue(on today: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let due, !done else { return false }
        return calendar.startOfDay(for: due) < calendar.startOfDay(for: today)
    }

    public static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

public struct TodoList: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public var title: String
    public let inbox: Bool
    public let openCount: Int
    public var todos: [Todo]

    public var open: [Todo] { todos.filter { !$0.done } }
    public var done: [Todo] { todos.filter(\.done) }
}

extension Operations {
    static let todoFields = """
    fragment TodoFields on Todo { id text dueOn done madeBy listId source { id title key } }
    """

    public struct TodoListsResult: Decodable, Sendable {
        public let todoLists: [TodoList]
    }

    public static let todoLists = Operation<Empty, TodoListsResult>(name: "TodoLists", document: """
    query TodoLists { todoLists { id title inbox openCount todos { ...TodoFields } } }
    \(todoFields)
    """)

    public struct AddTodoVariables: Encodable, Sendable {
        public var text: String
        public var listId: String?
        public var dueOn: String?

        public init(text: String, listId: String? = nil, dueOn: String? = nil) {
            self.text = text
            self.listId = listId
            self.dueOn = dueOn
        }
    }

    public struct AddTodoResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let todo: Todo
        }

        public let addTodo: Payload
    }

    public static let addTodo = Operation<AddTodoVariables, AddTodoResult>(name: "AddTodo", document: """
    mutation AddTodo($text: String!, $listId: ID, $dueOn: ISO8601Date) {
      addTodo(input: { text: $text, listId: $listId, dueOn: $dueOn }) { todo { ...TodoFields } }
    }
    \(todoFields)
    """)

    public struct ChangeTodoVariables: Encodable, Sendable {
        public var id: String
        public var text: String?
        public var done: Bool?
        public var dueOn: String?
        public var listId: String?

        public init(_ todo: Todo, text: String? = nil, done: Bool? = nil, dueOn: String?? = .none, listId: String? = nil) {
            self.id = todo.id
            self.text = text
            self.done = done
            self.dueOn = dueOn ?? todo.dueOn
            self.listId = listId
        }

        enum CodingKeys: String, CodingKey {
            case id, text, done, dueOn, listId
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
            try container.encodeIfPresent(text, forKey: .text)
            try container.encodeIfPresent(done, forKey: .done)
            try container.encodeIfPresent(listId, forKey: .listId)
            try container.encode(dueOn, forKey: .dueOn)
        }
    }

    public struct ChangeTodoResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let todo: Todo
        }

        public let changeTodo: Payload
    }

    public static let changeTodo = Operation<ChangeTodoVariables, ChangeTodoResult>(name: "ChangeTodo", document: """
    mutation ChangeTodo($id: ID!, $text: String, $done: Boolean, $dueOn: ISO8601Date, $listId: ID) {
      changeTodo(input: { id: $id, text: $text, done: $done, dueOn: $dueOn, listId: $listId }) { todo { ...TodoFields } }
    }
    \(todoFields)
    """)

    public struct RemoveTodoResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let id: String
        }

        public let removeTodo: Payload
    }

    public static let removeTodo = Operation<IdVariables, RemoveTodoResult>(name: "RemoveTodo", document: """
    mutation RemoveTodo($id: ID!) { removeTodo(input: { id: $id }) { id } }
    """)

    public struct SaveTodoListVariables: Encodable, Sendable {
        public var id: String?
        public var title: String

        public init(id: String? = nil, title: String) {
            self.id = id
            self.title = title
        }
    }

    public struct SaveTodoListResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public struct Saved: Decodable, Sendable {
                public let id: String
                public let title: String
            }

            public let list: Saved
        }

        public let saveTodoList: Payload
    }

    public static let saveTodoList = Operation<SaveTodoListVariables, SaveTodoListResult>(name: "SaveTodoList", document: """
    mutation SaveTodoList($id: ID, $title: String!) { saveTodoList(input: { id: $id, title: $title }) { list { id title } } }
    """)

    public struct RemoveTodoListResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let id: String
        }

        public let removeTodoList: Payload
    }

    public static let removeTodoList = Operation<IdVariables, RemoveTodoListResult>(name: "RemoveTodoList", document: """
    mutation RemoveTodoList($id: ID!) { removeTodoList(input: { id: $id }) { id } }
    """)
}
