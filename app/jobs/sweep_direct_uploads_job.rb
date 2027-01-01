class SweepDirectUploadsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every { DirectUpload.lapsed.find_each(&:lapse!) }
  end
end
