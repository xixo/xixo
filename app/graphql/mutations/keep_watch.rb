# frozen_string_literal: true

module Mutations
  class KeepWatch < BaseMutation
    description "Remembers how far the person signed in has watched a video."

    argument :feed_id, ID, required: true
    argument :seconds, Float, required: true
    argument :length, Float, required: false, description: "How long the video plays. A place in its last moments counts as finished."
    argument :finished, Boolean, required: false, default_value: false

    field :watch, Types::WatchType, null: false

    def resolve(feed_id:, seconds:, finished:, length: nil)
      subject = context[:grant].speaks_for.presence || refused("This token does not speak for a person.")
      feed = feed!(feed_id)
      refused("Only a video keeps a place.") unless MimeType.video?(feed.mime.to_s)

      { watch: Watch.keep!(feed, subject, seconds: seconds, length: length, finished: finished) }
    end
  end
end
