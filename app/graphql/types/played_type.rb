module Types
  class PlayedType < Types::BaseObject
    grants "xixo:catalog:read"

    description "Something the person signed in played, and how often."

    field :plays, Integer, null: false
    field :feed, Types::FeedType
    field :episode, Types::EpisodeType
  end
end
