# frozen_string_literal: true

module Types
  class UpdateCheckLineType < Types::BaseObject
    grants "xixo:settings:read"

    description "One thing xixo tried after it started on a new build."

    field :key, String, null: false, hash_key: "key", description: "database, search, queue, hub, storage, or models."
    field :ok, Boolean, null: false, hash_key: "ok", description: "Whether it worked."
    field :says, String, null: false, hash_key: "says", description: "What happened, in a sentence."
    field :at, String, hash_key: "at", description: "When it was tried."
  end
end
