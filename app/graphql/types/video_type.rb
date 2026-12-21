# frozen_string_literal: true

module Types
  class VideoType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A video file xixo knows as a movie or as an episode of a TV show."

    field :id, ID, null: false
    field :kind, String, null: false, description: "movie or episode."
    field :show_key, ID, null: false, method: :detail_key, description: "The movie or show it belongs to, for the shown query."
    field :season, Integer
    field :episode, Integer
    field :title, String, description: "The episode's title, from the details resource or from the file's name."
    field :aired, String, description: "The day the episode first aired, as YYYY-MM-DD."
    field :summary, String
    field :seconds, Float, description: "How long it plays."
    field :feed, Types::FeedType, null: false, description: "The catalog item that holds the file."

    def title = object.kind == Video::EPISODE ? object.episode_named : object.title
    def aired = object.detail&.episode(object.season, object.episode)&.dig("aired")
    def summary = object.detail&.episode(object.season, object.episode)&.dig("summary")
  end
end
