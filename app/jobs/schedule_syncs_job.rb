class ScheduleSyncsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every do
      Resource.due_for_sync.find_each do |resource|
        resource.sync! if resource.syncable?
      end
    end
  end
end
