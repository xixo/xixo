# frozen_string_literal: true

module Types
  class TodoListType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A todo list. Each person sees their own lists. \"To do\" is the list xixo adds the tasks it finds " \
                "in a person's notes and voice memos to."

    DONE_SHOWN = 20

    field :id, ID, null: false
    field :title, String, null: false
    field :inbox, Boolean, null: false, description: "Whether this is \"To do\", where xixo adds what it finds."
    field :open_count, Integer, null: false, description: "How many todos on it are not checked off."
    field :todos, [ Types::TodoType ], null: false,
          description: "Its open todos in order, then the 20 checked off most recently."

    def open_count = object.todos.open.count

    def todos
      object.todos.open.includes(:feed).to_a +
        object.todos.where.not(done_at: nil).reorder(done_at: :desc).limit(DONE_SHOWN).includes(:feed).to_a
    end
  end
end
