# frozen_string_literal: true

module Types
  class ScheduleType < Types::BaseObject
    grants "xixo:catalog:read"

    field :id, ID, null: false
    field :prompt, String, null: false
    field :turns, Integer
    field :interval, Integer, description: "Seconds between runs. Null when it only runs by hand."
    field :next_run_at, GraphQL::Types::ISO8601DateTime
    field :paused_at, GraphQL::Types::ISO8601DateTime
    field :ran_at, GraphQL::Types::ISO8601DateTime
    field :scheduled, Boolean, null: false
    field :organizes, Boolean, null: false,
          description: "For a charter: whether its moves start as it proposes them, up to the caps, instead of waiting " \
                       "for a person."
    field :moves_per_run, Integer, null: false, description: "For a charter that organizes: the most files one run moves."
    field :bytes_per_run, GraphQL::Types::BigInt, null: false, description: "For a charter that organizes: the most bytes one run moves."

    def moves_per_run = object.moves_allowed
    def bytes_per_run = object.bytes_allowed

    def scheduled = object.scheduled?
  end
end
