class ForgetLonelyFacetsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { Feed.forget_lonely! }
  end
end
