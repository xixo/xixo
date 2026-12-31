class SweepRunsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every do
      delete_settled
    end
  end

  private

    def delete_settled
      retention = Rails.configuration.xixo.run_retention
      return if retention.zero?

      Run.where.not(status: Run::OPEN)
         .where(finished_at: ...retention.ago)
         .in_batches(of: 1_000)
         .delete_all
    end
end
