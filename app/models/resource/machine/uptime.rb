class Resource
  class Machine
    module Uptime
      WINDOW = 10
      STEADY = 9
      KEPT = 14

      module_function

      def today
        Time.current.utc.to_date
      end

      def noted(days, on = today)
        (dates(days) | [ on ]).sort.last(KEPT).map(&:iso8601)
      end

      def online_days(days, on = today)
        first = on - (WINDOW - 1)

        dates(days).count { |day| day.between?(first, on) }
      end

      def steady?(days, on = today)
        online_days(days, on) >= STEADY
      end

      def dates(days)
        Array(days).grep(String).filter_map { |day| date(day) }.uniq
      end

      def date(day)
        Date.iso8601(day)
      rescue Date::Error
        nil
      end
    end
  end
end
