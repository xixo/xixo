# frozen_string_literal: true

module Mutations
  class ChangeTodo < BaseMutation
    description "Changes a todo: its text, its due date, whether it is done, or the list it is on."

    argument :id, ID, required: true
    argument :text, String, required: false
    argument :done, Boolean, required: false
    argument :due_on, GraphQL::Types::ISO8601Date, required: false, description: "Null clears the due date."
    argument :list_id, ID, required: false, description: "Moves it to the end of this list."

    field :todo, Types::TodoType, null: false

    def resolve(id:, **given)
      todo = Todo.visible_to(context[:grant]).find_by(id: id) || refused("no todo with id #{id}")

      todo.text = given[:text] if given.key?(:text)
      todo.due_on = given[:due_on] if given.key?(:due_on)
      todo.save!
      given[:done] ? todo.check! : todo.uncheck! if given.key?(:done)
      todo.move!(todo_list!(given[:list_id])) if given[:list_id]

      { todo: todo }
    rescue ActiveRecord::RecordInvalid => e
      refused(e.record.errors.full_messages.to_sentence)
    end
  end
end
