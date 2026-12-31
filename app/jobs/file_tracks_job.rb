class FileTracksJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { Track.catch_up! }
  end
end
