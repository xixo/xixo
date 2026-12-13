# frozen_string_literal: true

module Types
  class SliceType < Types::BaseObject
    description "A slice of the catalog, as a view keeps it."

    field :machine_id, ID
    field :resource_id, ID
    field :analysis, String
    field :kind, String, description: "The kind of file, when the slice names one."
    field :kinds, [ String ], description: "The kinds of file, when the slice names more than one."
    field :within, String, description: "day, week, month, or year: added in that span before now."
    field :since, GraphQL::Types::ISO8601DateTime
    field :before, GraphQL::Types::ISO8601DateTime
  end
end
