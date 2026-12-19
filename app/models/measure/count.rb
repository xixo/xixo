class Measure
  class Count
    CATCHES_UP = 2.days

    SETTLED = <<~SQL.squish.freeze
      SELECT date_trunc('hour', finished_at) AS hour,
             count(*) FILTER (WHERE status = 'done') AS finished,
             count(*) FILTER (WHERE status = 'failed') AS failed,
             count(*) - count(DISTINCT feed_id) AS repeated,
             percentile_cont(0.5) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM finished_at - started_at)) AS typical_seconds,
             max(EXTRACT(EPOCH FROM finished_at - started_at)) AS slowest_seconds
      FROM analyses
      WHERE tenant_id = :tenant AND status IN ('done', 'failed') AND finished_at >= :from AND finished_at < :to
      GROUP BY 1
    SQL

    TURNS = <<~SQL.squish.freeze
      SELECT date_trunc('hour', analyses.finished_at) AS hour, turn->>'model' AS label,
             count(*) AS model_calls,
             count(*) FILTER (WHERE turn->>'error' IS NOT NULL) AS model_failures,
             coalesce(sum((turn->>'ms')::float), 0) / 1000 AS model_seconds
      FROM analyses, jsonb_array_elements(analyses.turns) AS turn
      WHERE tenant_id = :tenant AND status IN ('done', 'failed') AND finished_at >= :from AND finished_at < :to
        AND turn->>'model' IS NOT NULL
      GROUP BY 1, 2
    SQL

    COUNTED = %w[finished failed repeated].freeze
    TIMED = %w[typical_seconds slowest_seconds].freeze
    MODEL = %w[model_calls model_failures model_seconds].freeze

    def initialize(now: Time.current)
      @to = now.utc.beginning_of_hour
      @last = @to - 1.hour
    end

    def call
      @from = [ Measure.where(name: "finished").maximum(:hour)&.+(1.hour), @to - CATCHES_UP ].compact.max
      return if @from >= @to

      rows = settled + turns + standing
      Measure.insert_all(rows, unique_by: %i[tenant_id name label hour])
    end

    private

      def settled
        found = read(SETTLED).index_by { |row| hour_of(row) }

        hours.flat_map do |hour|
          held = found.fetch(hour, {})
          COUNTED.map { |name| row(name, hour, held[name].to_i) } +
            TIMED.filter_map { |name| row(name, hour, held[name]) if held[name] }
        end
      end

      def turns
        read(TURNS).flat_map do |held|
          MODEL.map { |name| row(name, hour_of(held), held[name], label: held["label"]) }
        end
      end

      def standing
        held = Analysis.where(status: %w[queued running parked]).group(:status).count
        rows = [ row("queued", @last, held["queued"].to_i), row("running", @last, held["running"].to_i), row("waiting", @last, held["parked"].to_i) ]
        rows << row("queue_wait_seconds", @last, queue_wait) if Tenant.lone?
        rows
      end

      def queue_wait
        oldest = SolidQueue::ReadyExecution.minimum(:created_at)
        oldest ? [ Time.current - oldest, 0 ].max : 0
      end

      def hours
        Array.new(((@to - @from) / 1.hour).to_i) { |index| @from + index.hours }
      end

      def read(sql)
        Analysis.connection.select_all(
          Analysis.sanitize_sql_array([ sql, { tenant: Current.tenant.id, from: @from, to: @to } ])
        ).to_a
      end

      def hour_of(row)
        row["hour"].is_a?(String) ? Time.find_zone("UTC").parse(row["hour"]) : row["hour"].utc
      end

      def row(name, hour, value, label: "")
        { tenant_id: Current.tenant.id, name: name, label: label.to_s.truncate(120), hour: hour, value: value.to_f }
      end
  end
end
