# frozen_string_literal: true

module Mutations
  class RemoveTodo < BaseMutation
    description "Deletes a todo."

    argument :id, ID, required: true

    field :id, ID, null: false

    def resolve(id:)
      todo = Todo.visible_to(context[:grant]).find_by(id: id) || refused("no todo with id #{id}")
      todo.destroy!

      { id: todo.id }
    end
  end
end
