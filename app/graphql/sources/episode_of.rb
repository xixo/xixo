# frozen_string_literal: true

module Sources
  class EpisodeOf < GraphQL::Dataloader::Source
    def fetch(ids)
      held = Episode.where(feed_id: ids).index_by(&:feed_id)

      ids.map { |id| held[id] }
    end
  end
end
