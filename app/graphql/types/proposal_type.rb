# frozen_string_literal: true

module Types
  class ProposalType < Types::BaseObject
    grants "xixo:resources:read"

    description "A move a space's charter proposed: one file, the folder inside the space it belongs in, and why. " \
                "A person approves or declines it, and an approval starts a move run. For a twin, a file whose exact " \
                "bytes the space already holds, it proposes removing the copy outside the space instead."

    field :id, ID, null: false
    field :status, String, null: false,
          description: "proposed, approved, declined, moving, done, or failed, then returning or returned once a move is undone."
    field :kind, String, null: false, description: "move, or remove for a twin."
    field :into, String, null: false, description: "The folder inside the space, with the layout's date, empty for its top."
    field :twin_path, String, description: "For a twin: the path in the space that already holds the same bytes."
    field :reason, String, null: false, description: "Why the charter put it there, in a sentence."
    field :from_key, String, description: "The key of the folder resource the file lives in now."
    field :from_path, String, description: "The file's path in that folder."
    field :size, GraphQL::Types::BigInt, description: "The file's size in bytes, when its folder reported one."
    field :feed, Types::FeedType, null: false, description: "The file."
    field :run, Types::RunType, description: "The move run, once approved."
    field :decided_by, String, description: "Who approved or declined it."
    field :decided_at, GraphQL::Types::ISO8601DateTime
    field :undoable, Boolean, null: false,
          description: "Whether undoProposal sends the file back now: a finished move, within 30 days of its approval, " \
                       "whose file still lives in the space."
    field :undo_until, GraphQL::Types::ISO8601DateTime, description: "When the 30 days to undo it end."
    field :undo_error, String, description: "Why the last move back did not finish, when it did not."
    field :undone_at, GraphQL::Types::ISO8601DateTime, description: "When the file arrived back where it came from."
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false

    def from_key = object.from_resource&.key
    def undoable = object.undoable?
  end
end
