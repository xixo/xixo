# frozen_string_literal: true

module Types
  class AlbumType < Types::BaseObject
    grants "xixo:catalog:read"

    description "The tracks that share an album title and an album artist. xixo groups them from the tags in " \
                "each file and from the folder a numbered file sits in. The last album, with the key \"singles\", holds the " \
                "tracks that name an artist and no album."

    field :key, ID, null: false
    field :title, String, null: false
    field :artist, String
    field :year, Integer
    field :track_count, Integer, null: false
    field :seconds, Float, description: "How long the whole album plays."
    field :art_url, String, description: "Its front cover, when a music details resource found one."
    field :cover, Types::FeedType, description: "A track whose thumbnail stands for the album."
    field :added_at, GraphQL::Types::ISO8601DateTime, description: "When its newest track joined the catalog."
    field :played_at, GraphQL::Types::ISO8601DateTime,
          description: "When the person signed in last played one of its tracks. Null when they have not."
    field :tracks, [ Types::TrackType ], null: false,
          description: "Its tracks by disc, then by number. Singles are by artist, then by title." do
      argument :limit, Integer, required: false, default_value: Album::TRACKS,
                                description: "How many tracks to give, #{Album::TRACKS} at most."
    end

    def tracks(limit:) = object.tracks(context[:grant], limit: limit)
  end
end
