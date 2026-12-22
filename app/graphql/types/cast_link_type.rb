# frozen_string_literal: true

module Types
  class CastLinkType < Types::BaseObject
    grants "xixo:catalog:read"
    description "A link to one song, video, or cover that opens without signing in, until it expires."

    field :path, String, null: false, description: "The path it was made for."
    field :url, String, null: false, description: "The link, as a path on this server."
    field :content_type, String, null: false
  end
end
