# frozen_string_literal: true

module Types
  class FoundPodcastType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A show in the Apple Podcasts directory that this xixo can follow."

    field :title, String, null: false
    field :author, String
    field :art_url, String, description: "Its cover."
    field :address, String, null: false, description: "The address of its feed, which followPodcast takes."
    field :podcast_id, ID, description: "The show on this xixo, when it is already here."
  end
end
