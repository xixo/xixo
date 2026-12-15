class RetagFeedsJob < ApplicationJob
  queue_as :analysis
  across_tenants!

  def perform
    Tenant.find_each { |tenant| Tenant.switch(tenant) { Feed.retag_all! } }
  end
end
