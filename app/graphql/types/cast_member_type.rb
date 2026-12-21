# frozen_string_literal: true

module Types
  class CastMemberType < Types::BaseObject
    grants "xixo:catalog:read"

    description "Someone who appears in a movie or a show."

    field :name, String, null: false
    field :as, String, description: "The part they play, when the details resource names it."

    def name = object[:name]
    def as = object[:as]
  end
end
