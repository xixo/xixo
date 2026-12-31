class ScheduleChecksJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every do
      Resource.due_for_check.find_each { |resource| CheckResourceJob.perform_later(resource.id) }
    end
  end
end
