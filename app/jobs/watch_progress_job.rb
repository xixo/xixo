class WatchProgressJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "watch_progress", on_conflict: :discard

  def perform
    Tenant.every { Problem.checked!(Problem::Watch.new.call) }
  end
end
