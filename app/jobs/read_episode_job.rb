class ReadEpisodeJob < ApplicationJob
  queue_as :analysis

  limits_concurrency to: 1, key: ->(tenant_id, *) { "read_episode/#{tenant_id}" }, duration: 1.hour

  discard_on ActiveRecord::RecordNotFound

  def perform(_tenant_id, episode_id)
    episode = Episode.find(episode_id)
    return if episode.read?

    episode.trying_to_read!
    Episode::Reading.new(episode).call
  rescue Analyzer::Waiting, Resource::Failed, Resource::Unusable => e
    Rails.logger.warn("episode #{episode_id} is not read yet: #{e.class}: #{e.message.truncate(200)}")
  end
end
