module Types
  class ListeningType < Types::BaseObject
    grants "xixo:catalog:read"

    description "What the person signed in played over the last 7 or 30 days, beside what was added in the same " \
                "days. Only that person can read it."

    field :days, Integer, null: false, description: "The span it covers: 7 or 30 days."
    field :plays, Integer, null: false, description: "How many times they played something."
    field :seconds, Float, null: false, description: "How long they listened or watched, in seconds."
    field :added, Integer, null: false, description: "Files that joined the catalog in the same days, that they can read."
    field :recent, [ Types::PlayType ], null: false, description: "What they played last, newest first."
    field :most_played, [ Types::PlayedType ], null: false, description: "What they played most, most first."
  end
end
