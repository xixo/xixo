class SaveEpisodeJob < ApplicationJob
  queue_as :default

  limits_concurrency to: 2, key: ->(tenant_id, *) { "save_episode/#{tenant_id}" }, duration: 2.hours

  discard_on ActiveRecord::RecordNotFound

  retry_on Download::Failed, wait: :polynomially_longer, attempts: 3 do |job, error|
    job.give_up(error)
  end

  def perform(_tenant_id, episode_id)
    Episode.find(episode_id).fetch!
  rescue Download::Blocked, Download::TooBig, Intake::Unusable, Podcast::Source::Unreadable => e
    give_up(e)
  end

  def give_up(error)
    Episode.find_by(id: arguments[1])&.failed!(Podcast.told(error))
  end
end
