# frozen_string_literal: true

module Sources
  class LatestEpisodes < GraphQL::Dataloader::Source
    def initialize(part)
      @part = part
    end

    def fetch(ids)
      grouped = Episode.where(podcast_id: ids).group(:podcast_id)
      found = @part == :count ? grouped.count : grouped.maximum(:published_at)

      ids.map { |id| found[id] || (0 if @part == :count) }
    end
  end
end
