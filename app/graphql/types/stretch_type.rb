# frozen_string_literal: true

module Types
  class StretchType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A stretch of a recording, in seconds from its start."

    field :from, Float, null: false, hash_key: "from"
    field :to, Float, null: false, hash_key: "to"
  end
end
