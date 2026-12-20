# frozen_string_literal: true

module Types
  class ChapterType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A named part of an episode."

    field :at, Float, null: false, hash_key: "at", description: "How many seconds in it starts."
    field :title, String, null: false, hash_key: "title"
  end
end
