class LinkRolloutJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "link_rollout", on_conflict: :discard

  def perform
    Tenant.every { LinkRollout.tend! }
  end
end
