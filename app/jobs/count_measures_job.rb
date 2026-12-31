class CountMeasuresJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "count_measures", on_conflict: :discard

  def perform
    Tenant.every do
      Measure::Count.new.call
      Measure.tidy!
    end
  end
end
