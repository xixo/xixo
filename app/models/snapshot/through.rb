class Snapshot
  class Through
    THREADS = 4
    MOST_REQUESTS = 400
    MOST_EACH = 10.megabytes
    ASKED_WITH = %w[accept accept-language cookie origin referer user-agent].freeze

    def initialize(machine)
      @machine = machine
      @tenant = Current.tenant
      @workers = Concurrent::FixedThreadPool.new(THREADS)
      @asked = Concurrent::AtomicFixnum.new
      @refusal = Concurrent::AtomicReference.new
    end

    def answer(request)
      first = @asked.increment == 1
      return request.abort if @asked.value > MOST_REQUESTS || !request.method.to_s.casecmp?("get")

      request.status = :responded
      @workers.post { fulfill(request, first) }
    rescue Concurrent::RejectedExecutionError
      nil
    end

    def settled!
      raise Failed, @refusal.get if @refusal.get
    end

    def stop
      @workers.kill
    end

    private

      def fulfill(request, first)
        page = fetched(request)
        request.respond(responseCode: page.status, responseHeaders: page.headers, body: page.body)
      rescue StandardError => e
        @refusal.set(e.message) if first
        refuse(request)
      end

      def refuse(request)
        request.abort
      rescue Ferrum::Error
        nil
      end

      def fetched(request)
        Rails.application.executor.wrap do
          Tenant.switch(@tenant) do
            @machine.page(request.url, headers: sent(request), limit: MOST_EACH)
          end
        end
      end

      def sent(request)
        request.headers.to_h.select { |name, _| ASKED_WITH.include?(name.to_s.downcase) }.transform_values(&:to_s)
      end
  end
end
