class RetagFeedsJob < ApplicationJob
  queue_as :analysis
  across_tenants!

  def perform
    Tenant.every { Feed.retag_all! }
  end
end
