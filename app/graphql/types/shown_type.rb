# frozen_string_literal: true

module Types
  class ShownType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A movie or a TV show. xixo groups video files by the title and year in their names, or by the show " \
                "and season and episode numbers. A movie and TV details resource fills in the rest."

    field :key, ID, null: false
    field :kind, String, null: false, description: "movie or episode."
    field :title, String, null: false
    field :year, Integer
    field :summary, String
    field :genres, [ String ], null: false
    field :cast, [ Types::CastMemberType ], null: false
    field :directors, [ String ], null: false
    field :runtime, Integer, description: "Minutes, as the details resource gives them."
    field :found, Boolean, null: false, method: :found?, description: "Whether a movie and TV details resource matched it."
    field :count, Integer, null: false, description: "How many files it has: copies of a movie, or episodes of a show."
    field :seconds, Float, description: "How long all of its files play."
    field :poster_url, String, description: "Its poster, when a movie and TV details resource found one."
    field :feed, Types::FeedType, description: "A file that stands for it. For a movie, the file to play."
    field :episodes, [ Types::VideoType ], null: false,
          description: "Its files by season, then by episode." do
      argument :limit, Integer, required: false, default_value: Shown::EPISODES,
                                description: "How many to give, #{Shown::EPISODES} at most."
    end

    def episodes(limit:) = object.episodes(context[:grant], limit: limit)
  end
end
