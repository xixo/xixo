# frozen_string_literal: true

module Mutations
  class OpenPodcast < BaseMutation
    description "Reads a show and lists its episodes, so you can play them before you follow it. " \
                "xixo forgets a show that nobody follows or opens for #{Podcast::LEFT_AFTER.in_days.to_i} days, unless it has saved episodes."

    argument :address, String, required: true,
                               description: "The address of its feed, its website, or its page on Apple Podcasts."

    field :podcast, Types::PodcastType, null: false

    def resolve(address:)
      { podcast: Podcast.open!(address) }
    rescue Podcast::Source::Unreadable, Download::Failed => e
      refused(Podcast.told(e))
    end
  end
end
