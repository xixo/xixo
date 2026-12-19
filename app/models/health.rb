module Health
  LATE_QUEUE = 10.minutes
  QUIET_WORKER = "300"

  class << self
    def checks
      { database: database?, search: SearchIndex.healthy?, queue: queue?, worker: worker? }
    end

    def serving? = checks.values_at(:database, :search).all?

    def quiet_worker
      Integer(ENV.fetch("XIXO_WORKER_QUIET_SECONDS", QUIET_WORKER), 10).seconds
    end

    private

      def database?
        safely { ActiveRecord::Base.connection.select_value("SELECT 1") == 1 }
      end

      def queue?
        safely do
          oldest = SolidQueue::ReadyExecution.minimum(:created_at)
          oldest.nil? || oldest > LATE_QUEUE.ago
        end
      end

      def worker?
        return true if Switch.on?("SOLID_QUEUE_IN_PUMA")

        safely do
          heartbeat = SolidQueue::Process.where(kind: "Worker").maximum(:last_heartbeat_at)
          heartbeat.present? && heartbeat > quiet_worker.ago
        end
      end

      def safely
        yield
      rescue StandardError
        false
      end
  end
end
