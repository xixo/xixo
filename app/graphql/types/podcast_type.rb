# frozen_string_literal: true

module Types
  class PodcastType < Types::BaseObject
    grants "xixo:catalog:read"

    description "A podcast. xixo checks each show it follows every hour, and saves the audio of new episodes to " \
                "your storage. Everyone who uses this xixo shares the same shows."

    field :id, ID, null: false
    field :title, String, null: false
    field :author, String
    field :description, String
    field :website, String
    field :art_url, String, description: "Its cover."
    field :following, Boolean, null: false,
          description: "Whether xixo checks it for new episodes. A show you stopped following stays while it has saved episodes."
    field :checked_at, GraphQL::Types::ISO8601DateTime, description: "When xixo last read its feed."
    field :error, String, description: "Why the last check failed."
    field :latest_at, GraphQL::Types::ISO8601DateTime, description: "When its newest episode came out."
    field :episodes, [ Types::EpisodeType ], null: false, description: "Its episodes, newest first." do
      argument :saved, Boolean, required: false, default_value: false, description: "Only the ones with saved audio."
      argument :offset, Integer, required: false, default_value: 0
      argument :limit, Integer, required: false, default_value: Episode::SHOWN,
                                description: "How many to give, #{Episode::MOST_SHOWN} at most."
    end
    field :episode_count, Integer, null: false

    def following = object.following?

    def latest_at = dataload_with(Sources::LatestEpisodes, :at)

    def episode_count = dataload_with(Sources::LatestEpisodes, :count)

    def episodes(saved:, offset:, limit:)
      held = saved ? object.episodes.saved : object.episodes

      held.newest_first.includes(feed: { references: :resource }).offset([ offset, 0 ].max).limit(limit.clamp(1, Episode::MOST_SHOWN))
    end

    private

      def dataload_with(source, part)
        dataloader.with(source, part).load(object.id)
      end
  end
end
