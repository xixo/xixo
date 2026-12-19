# frozen_string_literal: true

module Mutations
  class FollowPodcast < BaseMutation
    description "Follows a podcast, so xixo saves each new episode. Older episodes are listed, and saved when you ask."

    argument :address, String, required: false,
                                description: "The address of its feed, its website, or its page on Apple Podcasts."
    argument :id, ID, required: false, description: "A show you stopped following, to follow it again."

    field :podcast, Types::PodcastType, null: false

    def resolve(address: nil, id: nil)
      refused("There is no storage to save episodes to. Attach storage on Resources.") unless Resource.stores.exists?

      { podcast: id ? podcast!(id).follow! : Podcast.follow!(address) }
    rescue Podcast::Source::Unreadable, Download::Failed => e
      refused(Podcast.told(e))
    end
  end
end
