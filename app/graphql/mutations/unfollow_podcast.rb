# frozen_string_literal: true

module Mutations
  class UnfollowPodcast < BaseMutation
    description "Stops following a podcast. Its saved episodes stay. A show with none is removed."

    argument :id, ID, required: true

    field :podcast, Types::PodcastType, description: "Null when the show had no saved episodes."

    def resolve(id:)
      podcast = podcast!(id)
      podcast.unfollow!

      { podcast: podcast.destroyed? ? nil : podcast }
    end
  end
end
