class WatchProgressJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "watch_progress", on_conflict: :discard

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) { Problem.checked!(Problem::Watch.new.call) }
    rescue StandardError => e
      Rails.error.report(e, handled: true)
    end
  end
end
