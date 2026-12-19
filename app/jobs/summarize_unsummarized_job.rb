class SummarizeUnsummarizedJob < ApplicationJob
  queue_as :analysis

  BATCH = ResumeParkedJob::BATCH
  AGAIN_IN = 1.minute

  limits_concurrency to: 1, key: ->(*) { "summarize-unsummarized/#{Current.tenant&.id}" }, duration: 5.minutes

  def perform
    return unless Analyzer.answering?

    room = [ BATCH - Analysis.where(status: "queued").count, 0 ].max

    held = Feed.owed_a_summary(since: Analyzer.models_changed_at).order(:id).limit(room + 1).to_a
    held.first(room).each { |feed| feed.analyze!(cause: "sync") }

    again if held.size > room
  end

  private

    def again
      return unless Rails.cache.write("summarize-unsummarized/#{Current.tenant&.id}/again", true, expires_in: AGAIN_IN, unless_exist: true)

      self.class.set(wait: AGAIN_IN).perform_later
    end
end
