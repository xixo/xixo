# frozen_string_literal: true

module Mutations
  class AddTodo < BaseMutation
    description "Adds a todo to the end of a list, or to \"To do\" when no list is given."

    argument :text, String, required: true
    argument :list_id, ID, required: false, description: "The list to add it to. Empty adds it to \"To do\"."
    argument :due_on, GraphQL::Types::ISO8601Date, required: false

    field :todo, Types::TodoType, null: false
    field :list, Types::TodoListType, null: false

    def resolve(text:, list_id: nil, due_on: nil)
      list = list_id ? todo_list!(list_id) : TodoList.inbox!(**TodoList.for(context[:grant]))
      todo = list.add!(text, due: due_on)

      { todo: todo, list: list }
    rescue ActiveRecord::RecordInvalid => e
      refused(e.record.errors.full_messages.to_sentence)
    end
  end
end
