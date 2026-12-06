# frozen_string_literal: true

module Types
  class ProposalType < Types::BaseObject
    grants "xixo:resources:read"

    description "A move a space's charter proposed: one file, the folder inside the space it belongs in, and why. " \
                "A person approves or declines it, and an approval starts a move run."

    field :id, ID, null: false
    field :status, String, null: false, description: "proposed, approved, declined, moving, done, or failed."
    field :into, String, null: false, description: "The folder inside the space, empty for its top."
    field :reason, String, null: false, description: "Why the charter put it there, in a sentence."
    field :from_key, String, description: "The key of the folder resource the file lives in now."
    field :from_path, String, description: "The file's path in that folder."
    field :size, GraphQL::Types::BigInt, description: "The file's size in bytes, when its folder reported one."
    field :feed, Types::FeedType, null: false, description: "The file."
    field :run, Types::RunType, description: "The move run, once approved."
    field :decided_by, String, description: "Who approved or declined it."
    field :decided_at, GraphQL::Types::ISO8601DateTime
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false

    def from_key = object.from_resource&.key
  end
end
