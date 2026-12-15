module Tool
  class Todos < Base
    tool_name "todos"
    scope "xixo:catalog:read"

    WRITE = "xixo:catalog:write".freeze
    SHOWN = 100
    DONE_SHOWN = 20
    CHANGES = %w[add check uncheck change remove make_list rename_list remove_list].freeze

    description <<~TEXT
      The todo lists of the person this call speaks for. do=lists answers with every list, its id,
      its title, and how many todos are open. "To do" is the list xixo adds the tasks it finds in
      notes and voice memos to. do=show with id answers with that list's open todos in order and the
      ones done most recently, each with its id, text, due date, and the id of the item it came from.
      do=add with text adds a todo, to the list named by list, its id or its title, which is made
      when no list has that title, or to "To do" when list is empty. due is a date written
      YYYY-MM-DD. from is the id of the catalog item it came from, and is left out when it came
      from no item. It answers with the todo and
      the text of every open todo on its list. do=check and do=uncheck with
      id mark a todo done or not done. do=change with id changes its text, its due date, or, with
      list, the list it is on. An empty due clears the date. do=remove with id deletes a todo.
      do=make_list with title makes a list, do=rename_list with id and title renames one, and
      do=remove_list with id deletes a list and every todo on it.
    TEXT

    input_schema(
      properties: {
        do: { type: "string", enum: %w[lists show] + CHANGES, description: "What to do." },
        id: { type: "string", description: "The id of the list for show, rename_list, and remove_list, or of the todo for check, uncheck, change, and remove." },
        list: { type: "string", description: "For add and change: the id or the title of a list." },
        text: { type: "string", description: "For add and change: one thing to do or to get, in a few words, such as \"Milk\" or \"Call the plumber\". Add each thing on its own." },
        due: { type: "string", description: "For add and change: the date it is due, YYYY-MM-DD." },
        from: { type: "string", description: "For add: the id of the catalog item the todo came from." },
        title: { type: "string", description: "For make_list and rename_list: the list's title." }
      },
      required: [ "do" ]
    )

    def self.call(server_context:, id: nil, list: nil, text: nil, due: nil, from: nil, title: nil, **held)
      verb = (held[:do] || held["do"]).to_s
      asked = { do: verb, id: id, list: list, text: text, due: due, from: from, title: title }.compact

      respond(server_context, asked) do
        Current.grant.reaches!(:catalog)
        Current.grant.permit!(WRITE) if CHANGES.include?(verb)

        case verb
        when "lists" then lists
        when "show" then shown(list!(id))
        when "add" then added(list, text, due, from)
        when "check" then told(todo!(id).tap { |todo| todo.check!(by: maker) })
        when "uncheck" then told(todo!(id).tap(&:uncheck!))
        when "change" then told(changed(todo!(id), text: text, due: due, list: list, asked: asked))
        when "remove" then { removed: todo!(id).destroy!.id.to_s }
        when "make_list" then listed(TodoList.create!(title: title, made_by: maker, **TodoList.for(Current.grant)))
        when "rename_list" then listed(list!(id).tap { |held| held.update!(title: title) })
        when "remove_list" then removed_list(list!(id))
        else raise ArgumentError, "no such action '#{verb}'"
        end
      end
    end

    def self.saying(arguments)
      case arguments[:do].to_s
      when "add" then "added #{arguments[:text].to_s.truncate(60).inspect} to #{arguments[:list].presence || TodoList::INBOX}"
      when "check" then "checked off a todo"
      when "uncheck" then "unchecked a todo"
      when "change" then "changed a todo"
      when "remove" then "removed a todo"
      when "make_list" then "made the list #{arguments[:title].to_s.inspect}"
      when "rename_list" then "renamed a list to #{arguments[:title].to_s.inspect}"
      when "remove_list" then "removed a list"
      else "read the todo lists"
      end
    end

    def self.lists
      held = TodoList.visible_to(Current.grant).in_order.to_a
      counts = Todo.where(todo_list_id: held.map(&:id)).open.group(:todo_list_id).count

      { lists: held.map { |list| { id: list.id.to_s, title: list.title, open: counts.fetch(list.id, 0) } } }
    end

    def self.shown(list)
      open = list.todos.open.limit(SHOWN).to_a
      done = list.todos.where.not(done_at: nil).reorder(done_at: :desc).limit(DONE_SHOWN).to_a

      listed(list).merge(open: open.map { |todo| told(todo) }, done: done.map { |todo| told(todo) })
    end

    def self.added(named, text, due, from)
      list = named.present? ? chosen(named) : TodoList.inbox!(**TodoList.for(Current.grant))
      feed = readable.find_by(id: from.to_s[/\A\d+\z/]) if from.present?
      feed = nil if feed && !seen?(feed)
      read!(feed) if feed

      todo = list.add!(text, due: Todo.due(due), feed: feed, made_by: maker)
      added = told(todo).merge(list: listed(list).merge(open: list.todos.open.limit(SHOWN).pluck(:text)))
      return added if from.blank? || feed

      added.merge(ignored: "no catalog item this run found has the id #{from.to_s.truncate(40)}, so the todo was added without one")
    end

    def self.changed(todo, text:, due:, list:, asked:)
      todo.text = text unless text.nil?
      todo.due_on = Todo.due(due) if asked.key?(:due)
      todo.save!
      todo.move!(chosen(list)) if list.present?
      todo
    end

    def self.removed_list(list)
      raise ArgumentError, "only a person removes a whole list. Remove its todos one by one instead" if Current.grant.agent?

      list.destroy!
      { removed: list.id.to_s }
    end

    def self.chosen(named)
      visible = TodoList.visible_to(Current.grant)
      visible.find_by(id: named.to_s[/\A\d+\z/]) || TodoList.named!(named, grant: Current.grant)
    end

    def self.list!(id)
      TodoList.visible_to(Current.grant).find_by(id: id) || raise(ArgumentError, "no list with id #{id}")
    end

    def self.todo!(id)
      Todo.visible_to(Current.grant).find_by(id: id) || raise(ArgumentError, "no todo with id #{id}")
    end

    def self.seen?(feed)
      Current.seen.nil? || Current.seen.include?(feed.id) || feed.id == Current.acting_for
    end

    def self.maker
      Current.grant.agent? ? "xixo" : "person"
    end

    def self.listed(list)
      { id: list.id.to_s, title: list.title }
    end

    def self.told(todo)
      {
        id: todo.id.to_s, text: todo.text, due: todo.due_on&.iso8601, done: todo.done?,
        from: todo.source_for(Current.grant)&.id&.to_s, list_id: todo.todo_list_id.to_s
      }.compact
    end
  end
end
