# frozen_string_literal: true

module Types
  class TodoType < Types::BaseObject
    grants "xixo:catalog:read"

    description "One thing to do on a todo list."

    field :id, ID, null: false
    field :text, String, null: false, description: "What to do, in a short sentence."
    field :due_on, GraphQL::Types::ISO8601Date, description: "The day it is due, when it has one."
    field :done, Boolean, null: false, description: "Whether it is checked off."
    field :done_at, GraphQL::Types::ISO8601DateTime, description: "When it was checked off."
    field :made_by, String, null: false, description: "person when someone added it, or xixo when xixo found it in a note or a voice memo."
    field :done_by, String, description: "person or xixo, for a todo that is checked off."
    field :list_id, ID, null: false, description: "The list it is on."
    field :source, Types::FeedType, description: "The item it came from, when the person reading can read it."
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false

    def done = object.done?
    def list_id = object.todo_list_id
    def source = object.source_for(context[:grant])
  end
end
