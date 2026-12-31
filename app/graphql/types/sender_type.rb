# frozen_string_literal: true

module Types
  class SenderType < Types::BaseObject
    grants "xixo:catalog:read"

    description "An address that email in the catalog was sent from."

    field :address, String, null: false, description: "The address, in lower case."
    field :name, String, description: "The name its latest message gives. Null when no message gives one."
    field :messages, Integer, null: false, description: "How many of its messages this token can read."
    field :latest_at, GraphQL::Types::ISO8601DateTime, null: false, description: "When its latest message was sent."
  end
end
