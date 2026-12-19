class CheckPodcastsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        Podcast.due.pluck(:id).each do |id|
          Podcast.where(id: id).update_all(next_check_at: Podcast::CHECKED_EVERY.from_now)
          CheckPodcastJob.perform_later(tenant.id, id)
        end
      end
    end
  end
end
