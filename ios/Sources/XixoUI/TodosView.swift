import SwiftUI
import XixoKit

struct TodosView: View {
    let connection: Connection
    var top: AnyView?
    var counted: ((Int) -> Void)?

    @Environment(Store.self) private var store
    @State private var lists: [TodoList] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var drafts: [String: String] = [:]
    @State private var editing: Todo?
    @State private var naming: TodoList?
    @State private var makingList = false
    @State private var title = ""
    @State private var showingDone = false
    @State private var checked = 0
    @FocusState private var adding: String?

    init(connection: Connection, top: AnyView? = nil, counted: ((Int) -> Void)? = nil) {
        self.connection = connection
        self.top = top
        self.counted = counted
    }

    var body: some View {
        if top == nil {
            content
                .navigationTitle("To do")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button { title = ""; makingList = true } label: {
                            Label("Make a list", systemImage: "plus.rectangle.on.rectangle")
                        }
                    }
                }
                .feedDestinations(connection: connection)
        } else {
            content.listStyle(.plain)
        }
    }

    private var openCount: Int {
        lists.reduce(0) { $0 + $1.open.count }
    }

    private var content: some View {
        List {
            if let top {
                top
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            if lists.isEmpty && loaded {
                Section {
                    addRow(to: nil)
                } footer: {
                    Text("xixo also adds the tasks it finds in your notes and voice memos here.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            ForEach(lists) { list in
                Section {
                    ForEach(list.open) { todo in
                        row(todo)
                    }
                    .onDelete { offsets in
                        let gone = offsets.map { list.open[$0] }
                        Task { for todo in gone { await remove(todo) } }
                    }
                    addRow(to: list)
                } header: {
                    header(list)
                } footer: {
                    if list.inbox && list.open.isEmpty {
                        Text("xixo adds the tasks it finds in your notes and voice memos here.")
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }

            let done = lists.flatMap(\.done)
            if !done.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showingDone) {
                        ForEach(done) { todo in row(todo) }
                    } label: {
                        Text("Done (\(done.count))").foregroundStyle(.secondary)
                    }
                }
            }

            if let failure {
                Text(failure).foregroundStyle(.red).font(.footnote)
            }

            if top != nil && loaded {
                Button { title = ""; makingList = true } label: {
                    Label("Make a list", systemImage: "plus.rectangle.on.rectangle")
                }
                .listRowSeparator(.hidden)
            }
        }
        .alert("Make a list", isPresented: $makingList) {
            TextField("Groceries", text: $title)
            Button("Cancel", role: .cancel) {}
            Button("Make") { Task { await save(nil, title) } }
        }
        .alert("Rename the list", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Title", text: $title)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let naming { Task { await save(naming, title) } } }
        }
        .sheet(item: $editing) { todo in
            TodoEditor(todo: todo, lists: lists) { text, due, listId in
                editing = nil
                Task {
                    await change(todo, .init(todo, text: text, dueOn: .some(due.map(Todo.day.string(from:))),
                                             listId: listId == todo.listId ? nil : listId))
                }
            } remove: {
                editing = nil
                Task { await remove(todo) }
            }
        }
        .refreshable { await load() }
        .task { await load() }
        .sensoryFeedback(.success, trigger: checked)
        .onChange(of: openCount) { _, count in if loaded { counted?(count) } }
        .onChange(of: loaded) { _, done in if done { counted?(openCount) } }
    }

    @ViewBuilder
    private func header(_ list: TodoList) -> some View {
        if list.inbox && lists.count == 1 {
            EmptyView()
        } else {
            named(list)
        }
    }

    private func named(_ list: TodoList) -> some View {
        HStack {
            Text(list.title)
            Spacer()
            if !list.inbox {
                Menu {
                    Button { title = list.title; naming = list } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { Task { await removeList(list) } } label: { Label("Delete the list", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.body)
                }
                .accessibilityLabel("\(list.title) options")
            }
        }
    }

    private func row(_ todo: Todo) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button { Task { await toggle(todo) } } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(todo.done ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todo.done ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 3) {
                Text(todo.text)
                    .strikethrough(todo.done)
                    .foregroundStyle(todo.done ? .secondary : .primary)

                if todo.due != nil || todo.source != nil {
                    HStack(spacing: 10) {
                        if let due = todo.due {
                            Label(due.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), systemImage: "calendar")
                                .foregroundStyle(todo.overdue() ? .red : .secondary)
                        }
                        if let source = todo.source {
                            NavigationLink(value: source.id) {
                                Label(source.shown, systemImage: todo.foundByXixo ? "sparkles" : "doc")
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    .labelStyle(.titleAndIcon)
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { editing = todo }
    }

    private func addRow(to list: TodoList?) -> some View {
        let key = list?.id ?? "new"
        return HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            TextField("Add a todo", text: Binding(get: { drafts[key, default: ""] }, set: { drafts[key] = $0 }))
                .focused($adding, equals: key)
                .submitLabel(.next)
                .onSubmit { Task { await add(to: list) } }
        }
    }

    private func load() async {
        do {
            lists = try await connection.run(Operations.todoLists, Empty()).todoLists
            failure = nil
        } catch where error.isCancellation {
        } catch {
            failure = store.failed(error)
        }
        loaded = true
    }

    private func add(to list: TodoList?) async {
        let key = list?.id ?? "new"
        let text = drafts[key, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        drafts[key] = ""
        adding = key
        do {
            let added = try await connection.run(Operations.addTodo, .init(text: text, listId: list?.id)).addTodo.todo
            await load()
            adding = added.listId == key ? key : added.listId
        } catch {
            drafts[key] = text
            failure = store.failed(error)
        }
    }

    private func toggle(_ todo: Todo) async {
        if !todo.done { checked += 1 }
        set(todo.id) { $0.done.toggle() }
        await change(todo, .init(todo, done: !todo.done))
    }

    private func change(_ todo: Todo, _ variables: Operations.ChangeTodoVariables) async {
        do {
            _ = try await connection.run(Operations.changeTodo, variables)
            await load()
        } catch {
            failure = store.failed(error)
            await load()
        }
    }

    private func remove(_ todo: Todo) async {
        do {
            _ = try await connection.run(Operations.removeTodo, .init(id: todo.id))
            await load()
        } catch {
            failure = store.failed(error)
        }
    }

    private func save(_ list: TodoList?, _ named: String) async {
        naming = nil
        let named = named.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !named.isEmpty else { return }

        do {
            _ = try await connection.run(Operations.saveTodoList, .init(id: list?.id, title: named))
            await load()
        } catch {
            failure = store.failed(error)
        }
    }

    private func removeList(_ list: TodoList) async {
        do {
            _ = try await connection.run(Operations.removeTodoList, .init(id: list.id))
            await load()
        } catch {
            failure = store.failed(error)
        }
    }

    private func set(_ id: String, _ change: (inout Todo) -> Void) {
        for index in lists.indices {
            if let at = lists[index].todos.firstIndex(where: { $0.id == id }) {
                change(&lists[index].todos[at])
            }
        }
    }
}

struct TodoEditor: View {
    let todo: Todo
    let lists: [TodoList]
    let save: (String, Date?, String) -> Void
    let remove: () -> Void

    @State private var text: String
    @State private var dated: Bool
    @State private var due: Date
    @State private var listId: String
    @Environment(\.dismiss) private var dismiss

    init(todo: Todo, lists: [TodoList], save: @escaping (String, Date?, String) -> Void, remove: @escaping () -> Void) {
        self.todo = todo
        self.lists = lists
        self.save = save
        self.remove = remove
        _text = State(initialValue: todo.text)
        _dated = State(initialValue: todo.due != nil)
        _due = State(initialValue: todo.due ?? .now)
        _listId = State(initialValue: todo.listId)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("What to do", text: $text, axis: .vertical)
                    .lineLimit(1...4)

                Section {
                    Toggle("Due date", isOn: $dated.animation())
                    if dated {
                        DatePicker("Due", selection: $due, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    }
                    Picker("List", selection: $listId) {
                        ForEach(lists) { list in Text(list.title).tag(list.id) }
                    }
                }

                if let source = todo.source {
                    Section {
                        LabeledContent(todo.foundByXixo ? "Found in" : "From", value: source.shown)
                    }
                }

                Section {
                    Button("Delete the todo", role: .destructive, action: remove)
                }
            }
            .navigationTitle("Todo")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(text, dated ? due : nil, listId) }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
