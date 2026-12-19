class CheckAfterUpdateJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "check_after_update", on_conflict: :discard

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) { UpdateCheck.run! if UpdateCheck.due? }
    rescue StandardError => e
      Rails.logger.warn("CheckAfterUpdateJob: #{tenant.subdomain}: #{e.class}: #{e.message}")
      Rails.error.report(e, handled: true)
    end
  end
end
