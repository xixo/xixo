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
    field :layout, String, null: false,
          description: "For a charter: how moves into the space are placed by the file's own date under the folder the " \
                       "charter names. year, month, or day for 2026, 2026/03, or 2026/03/14, or empty for no date."

    field :sources, [ String ], null: false,
          description: "For a charter: the keys of the folders it has looked through, which the space draws from. A " \
                       "file that arrives in one is put to the charter within minutes."

    def sources = Resource.where(id: object.source_ids).pluck(:key)
    def moves_per_run = object.moves_allowed
    def bytes_per_run = object.bytes_allowed

    def scheduled = object.scheduled?
  end
end
