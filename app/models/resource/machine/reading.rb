class Resource
  class Machine
    class Reading
      TAKEN = 16

      def initialize(machine, exchange, size:, request: nil, parent: nil, again: nil)
        @machine = machine
        @exchange = exchange
        @size = size
        @request = request
        @parent = parent
        @again = again
        @next = 0
        @written = 0
        @moved_at = Time.current
        @asked_at = Time.current
      end

      def file
        raise Resource::Failed, "#{@machine.key}: xixo link said nothing of the size it sent" unless @size.is_a?(Integer) && @size >= 0

        held = Tempfile.new("xixo-link", binmode: true)

        LinkExchange.apart do
          until done?
            taken = take { |bytes| held.write(bytes) }
            next if taken.positive?

            stalled! if Time.current - @moved_at > READ_STALLS_AFTER
            @machine.waiting
          end
        end

        held.flush
        held.rewind
        held
      rescue StandardError
        held&.close!
        raise
      end

      def each
        LinkExchange.apart do
          loop do
            taken = take { |bytes| yield bytes }
            next if taken.positive?
            break if finished?

            stalled! if Time.current - @moved_at > READ_STALLS_AFTER
            asked_again
            @machine.waiting
          end
        end
      end

      private

        def exchange
          @exchange ||= LinkExchange.uncached do
            LinkExchange.find_by(resource_id: @machine.id, request: @request, parent_id: @parent.id)
          end
        end

        def take
          return 0 if exchange.nil?

          chunks = LinkChunk.uncached do
            LinkChunk.where(link_exchange_id: exchange.id, seq: @next...(@next + TAKEN)).order(:seq).to_a
          end
          contiguous = chunks.each_with_index.take_while { |chunk, index| chunk.seq == @next + index }.map(&:first)
          return 0 if contiguous.empty?

          contiguous.each do |chunk|
            @written += chunk.bytes.bytesize
            raise Resource::Failed, "#{@machine.key}: xixo link sent more than it said it would" if @size && @written > @size

            yield chunk.bytes
          end
          @next += contiguous.size
          @moved_at = Time.current
          LinkChunk.where(id: contiguous.map(&:id)).delete_all

          contiguous.size
        end

        def done?
          return @written == @size if exchange.nil?

          held = LinkExchange.uncached { LinkExchange.find(exchange.id) }
          raise Refusal, "#{@machine.key}: xixo link said #{held.error}" if held.refused?

          @written == @size
        end

        def finished?
          held = LinkExchange.uncached { LinkExchange.find_by(id: exchange.id) }
          raise Resource::Failed, "#{@machine.key}: xixo link's answer was lost" if held.nil?
          raise Refusal, "#{@machine.key}: xixo link said #{held.error}" if held.refused?
          return false unless held.answered?

          said = held.result.to_h["size"]
          raise Resource::Failed, "#{@machine.key}: xixo link said nothing of the size it sent" unless said.is_a?(Integer) && said >= 0
          raise Resource::Failed, "#{@machine.key}: xixo link sent more than it said it would" if @written > said

          @written == said
        end

        def asked_again
          return if @again.nil? || @next.positive? || Time.current - @asked_at < @machine.asked_again_after

          @again.call
          @asked_at = Time.current
        end

        def stalled!
          exchange&.refuse!("stalled")

          raise Resource::Failed, "#{@machine.key}: xixo link stopped sending for #{READ_STALLS_AFTER.inspect}"
        end
    end
  end
end
