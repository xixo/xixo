class Measure < ApplicationRecord
  include TenantScoped

  KEPT_FOR = 13.months
  SUMMED = %w[finished failed repeated model_calls model_failures].freeze
  AVERAGED = %w[queued running waiting].freeze
  HIGHEST = %w[slowest_seconds queue_wait_seconds].freeze
  TYPICAL = "typical_seconds".freeze
  MODEL_SECONDS = "model_seconds".freeze
  NAMES = [ *SUMMED, *AVERAGED, *HIGHEST, TYPICAL, MODEL_SECONDS ].freeze
  STEPS = { 1 => 1.hour, 7 => 6.hours, 30 => 1.day }.freeze

  Series = Data.define(:name, :label, :points)
  Point = Data.define(:at, :value)

  validates :name, inclusion: { in: NAMES }
  validates :hour, :value, presence: true

  class << self
    def over(days)
      step = STEPS.fetch(days)
      held = where(hour: days.days.ago..).order(:hour).pluck(:name, :label, :hour, :value)
      spans = held.group_by { |name, label, hour, _| [ name, label, Time.at(hour.to_i - (hour.to_i % step.to_i)).utc ] }
                  .transform_values { |rows| rows.map(&:last) }

      spans.keys.group_by { |name, label, _| [ name, label ] }.sort.map do |(name, label), keys|
        Series.new(name: name, label: label.presence, points: keys.map { |key| Point.new(at: key.last, value: told(key, spans)) })
      end
    end

    def tidy!
      where(hour: ...KEPT_FOR.ago).delete_all
    end

    private

      def told(key, spans)
        name, label, at = key
        values = spans.fetch(key)
        case name
        when *SUMMED then values.sum
        when *HIGHEST then values.max
        when MODEL_SECONDS then values.sum / [ spans.fetch([ "model_calls", label, at ], []).sum, 1 ].max
        else values.sum / values.size
        end
      end
  end
end
