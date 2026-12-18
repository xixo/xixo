# frozen_string_literal: true

module Types
  class TrackType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A piece of music. xixo files an audio file as a track when the file carries an album or artist " \
                "tag, or when its name starts with a track number inside an album folder."

    field :id, ID, null: false
    field :title, String, null: false
    field :artist, String
    field :album, String
    field :album_key, ID, description: "The album it belongs to, for the album query. Null for a single."
    field :number, Integer, description: "Its place on the disc."
    field :disc, Integer
    field :year, Integer
    field :genre, String
    field :seconds, Float, description: "How long it plays."
    field :feed, Types::FeedType, null: false, description: "The catalog item that holds the file."
  end
end
