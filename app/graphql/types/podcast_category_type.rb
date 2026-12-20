module Types
  class PodcastCategoryType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A category of shows in the Apple Podcasts directory."

    field :id, ID, null: false
    field :name, String, null: false
  end
end
