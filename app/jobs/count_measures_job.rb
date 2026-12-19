class CountMeasuresJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "count_measures", on_conflict: :discard

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        Measure::Count.new.call
        Measure.tidy!
      end
    rescue StandardError => e
      Rails.error.report(e, handled: true)
    end
  end
end
