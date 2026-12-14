# frozen_string_literal: true

module Mutations
  class SaveTodoList < BaseMutation
    description "Makes a todo list for the person signed in, or renames one when given its id."

    argument :id, ID, required: false
    argument :title, String, required: true

    field :list, Types::TodoListType, null: false

    def resolve(title:, id: nil)
      list = id ? todo_list!(id) : TodoList.new(**TodoList.for(context[:grant]))
      list.update!(title: title)

      { list: list }
    rescue ActiveRecord::RecordInvalid => e
      refused(e.record.errors.full_messages.to_sentence)
    end
  end
end
