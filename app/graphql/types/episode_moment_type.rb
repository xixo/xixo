# frozen_string_literal: true

module Types
  class EpisodeMomentType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A few words said in an episode, and when."

    field :id, ID, null: false
    field :at, Float, null: false, description: "How many seconds in they start."
    field :till, Float, null: false
    field :words, String, null: false
    field :episode, Types::EpisodeType, null: false
  end
end
