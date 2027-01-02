# frozen_string_literal: true

module Types
  class WatchType < Types::BaseObject
    grants "xixo:catalog:read"

    description "How far the person signed in has watched one video."

    field :feed_id, ID, null: false, description: "The catalog item that holds the video."
    field :seconds, Float, null: false, description: "How many seconds in to start again. 0 once the video is finished."
    field :length, Float, description: "How long the video plays, as the player last gave it."
    field :finished, Boolean, null: false, method: :finished?
    field :at, GraphQL::Types::ISO8601DateTime, null: false, method: :updated_at, description: "When the person last watched it."
  end
end
