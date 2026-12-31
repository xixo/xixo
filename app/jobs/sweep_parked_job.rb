class SweepParkedJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { ResumeParkedJob.perform_later if Analysis.parked.exists? }
  end
end
