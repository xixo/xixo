class CheckPodcastsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  READ_AT_ONCE = 20
  HEARD_AT_ONCE = 3

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        Podcast.passed_by.destroy_all
        Podcast.due.pluck(:id).each do |id|
          Podcast.where(id: id).update_all(next_check_at: Podcast::CHECKED_EVERY.from_now)
          CheckPodcastJob.perform_later(tenant.id, id)
        end
        Episode.unread.newest_first.limit(READ_AT_ONCE).each(&:read_later!)
        Episode.owed_a_hearing(listening: Resource.for_declared_role(:transcription).present?)
               .newest_first.limit(HEARD_AT_ONCE).each { |episode| episode.feed.analyze!(cause: "sync") }
      end
    end
  end
end
