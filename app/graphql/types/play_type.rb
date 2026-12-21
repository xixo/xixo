module Types
  class PlayType < Types::BaseObject
    grants "xixo:catalog:read"

    description "One time the person signed in played something."

    field :id, ID, null: false
    field :started_at, GraphQL::Types::ISO8601DateTime, null: false
    field :seconds, Float, null: false, description: "How many seconds were heard."
    field :finished, Boolean, null: false
    field :feed, Types::FeedType, description: "The song, video, or recording, when this token can read it."
    field :episode, Types::EpisodeType, description: "The episode."

    def feed
      object.feed if object.feed && Feed.readable_by(context[:grant]).exists?(id: object.feed_id)
    end
  end
end
