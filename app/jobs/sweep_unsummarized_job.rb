class SweepUnsummarizedJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each { |tenant| Tenant.switch(tenant) { SummarizeUnsummarizedJob.perform_later } }
  end
end
