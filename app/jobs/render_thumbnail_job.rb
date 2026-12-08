class RenderThumbnailJob < ApplicationJob
  queue_as :previews

  limits_concurrency to: 2, key: "previews", duration: 5.minutes

  def perform(feed_id)
    feed = Feed.find_by(id: feed_id)
    QuickThumbnail.render!(feed) if feed
  end
end
