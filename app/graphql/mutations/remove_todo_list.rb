# frozen_string_literal: true

module Mutations
  class RemoveTodoList < BaseMutation
    description "Deletes a todo list and every todo on it."

    argument :id, ID, required: true

    field :id, ID, null: false

    def resolve(id:)
      list = todo_list!(id)
      list.destroy!

      { id: list.id }
    end
  end
end
