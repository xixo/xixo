class CheckPodcastJob < ApplicationJob
  queue_as :sync

  limits_concurrency to: 1, key: ->(_tenant_id, podcast_id) { "check_podcast/#{podcast_id}" }, duration: 10.minutes

  discard_on ActiveRecord::RecordNotFound

  def perform(_tenant_id, podcast_id)
    podcast = Podcast.find(podcast_id)
    podcast.check! if podcast.following?
  end
end
