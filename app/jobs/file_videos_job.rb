class FileVideosJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) { Video.catch_up!(tenant: tenant) }
    end
  end
end
