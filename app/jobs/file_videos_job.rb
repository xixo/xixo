class FileVideosJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { |tenant| Video.catch_up!(tenant: tenant) }
  end
end
