class ScheduleFeedsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { Schedule.due.find_each(&:run!) }
  end
end
