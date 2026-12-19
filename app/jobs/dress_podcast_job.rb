class DressPodcastJob < ApplicationJob
  queue_as :default
  self.log_arguments = false

  discard_on ActiveRecord::RecordNotFound

  def perform(_tenant_id, podcast_id, source)
    Podcast.find(podcast_id).dress!(source)
  rescue Download::Failed => e
    Rails.logger.warn("podcast #{podcast_id} keeps the cover it has: #{e.message.truncate(200)}")
  end
end
