class SweepUnsummarizedJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { SummarizeUnsummarizedJob.perform_later }
  end
end
