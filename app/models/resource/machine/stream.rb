class Resource
  class Machine
    class Stream
      include Enumerable

      def initialize(machine, exchange, &again)
        @machine = machine
        @exchange = exchange
        @again = again
        @settled = false
        @closed = false
      end

      def each
        return enum_for(:each) unless block_given?

        Reading.new(@machine, @exchange, size: nil, again: @again).each { |bytes| yield bytes }
        @settled = true
      rescue Refusal
        @settled = true
        raise
      ensure
        close if block_given?
      end

      def close
        return if @closed

        @closed = true
        LinkExchange.apart { LinkExchange.where(id: @exchange.id).delete_all }
        @machine.abandon(@exchange) unless @settled
      end
    end
  end
end
