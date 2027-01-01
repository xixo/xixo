class EraseTenantJob < ApplicationJob
  queue_as :sync

  across_tenants!

  def perform(id = nil)
    closing = id ? Tenant.where(id: id) : Tenant.closing

    closing.where.not(closing_at: nil).find_each do |tenant|
      Tenant::Erasure.new(tenant).run!
    rescue StandardError => e
      raise if id

      Rails.error.report(e, handled: true, context: { tenant: tenant.subdomain })
    end
  end
end
