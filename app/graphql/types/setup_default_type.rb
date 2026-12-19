# frozen_string_literal: true

module Types
  class SetupDefaultType < Types::BaseObject
    field :key, String, null: false, description: "Which default it is, such as `weather`."
    field :name, String, null: false
    field :does, String, null: false, description: "What it adds."
    field :sends, String, null: false, description: "What leaves the server while it is on."
    field :state, String, null: false,
          description: "`off`, `waiting` for its first check, `working`, or `failing` its last check."
    field :check_error, String, description: "What the last check said, when it failed."
    field :resource_id, ID, description: "The resource that answers for it. Empty while it is off."

    def check_error = object.held&.check_error
    def resource_id = object.held&.id
  end
end
