class Tally < ApplicationRecord
  include TenantScoped

  NAMES = %w[searches searches_empty].freeze

  validates :name, inclusion: { in: NAMES }
  validates :day, presence: true

  class << self
    def add(name, by = 1, on: Time.current.utc.to_date)
      raise ArgumentError, "#{name} is not something xixo tallies" unless NAMES.include?(name.to_s)

      tenant = Current.tenant
      return if tenant.nil? || by.to_i <= 0

      now = Time.current
      upsert(
        { tenant_id: tenant.id, day: on, name: name.to_s, count: by.to_i, created_at: now, updated_at: now },
        unique_by: %i[tenant_id day name],
        on_duplicate: Arel.sql("count = tallies.count + EXCLUDED.count, updated_at = EXCLUDED.updated_at")
      )
    end

    def counted(name, since:)
      where(name: name.to_s, day: since.to_date..).sum(:count)
    end
  end
end
