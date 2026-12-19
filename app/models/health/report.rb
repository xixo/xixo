module Health
  class Report
    Check = Data.define(:name, :passing, :detail)

    SHARED = %i[search queue worker].freeze

    def initialize(days)
      @days = days
    end

    def checks
      held = Health.checks
      held = held.except(*SHARED) unless Tenant.lone?

      held.map { |name, passing| Check.new(name: name.to_s, passing: passing, detail: nil) } + [ machines, models ].compact
    end

    def measures = Measure.over(@days)

    private

      def machines
        all = Resource::Machine.active.order(:id).to_a
        check("machines", all, all.reject(&:connected?)) { |names| "#{names} not connected." }
      end

      def models
        all = Resource.capable_of(:inference).shared.order(:id).to_a
        check("models", all, all.select(&:down?)) { |names| "#{names} not answering." }
      end

      def check(name, all, away)
        return if all.empty?

        told = yield("#{away.map(&:name).to_sentence} #{away.one? ? 'is' : 'are'}") if away.any?
        Check.new(name: name, passing: away.size < all.size, detail: told)
      end
  end
end
