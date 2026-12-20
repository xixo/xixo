class ConcludeAskJob < ApplicationJob
  queue_as :asked

  def perform(feed_id, analysis_id)
    feed = Feed.find_by(id: feed_id)
    analysis = feed&.analyses&.find_by(id: analysis_id)
    return if analysis.nil?

    Current.grant = analysis.grant(scopes: Feed::ASKING_SCOPES)
    Current.analysis = analysis
    Asking.new(feed, analysis: analysis).conclude!(analysis.step_result("text"))
  ensure
    Current.grant = nil
    Current.analysis = nil
  end
end
