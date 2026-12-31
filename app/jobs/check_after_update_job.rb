class CheckAfterUpdateJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "check_after_update", on_conflict: :discard

  def perform
    Tenant.every { UpdateCheck.run! if UpdateCheck.due? }
  end
end
