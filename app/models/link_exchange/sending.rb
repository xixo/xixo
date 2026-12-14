class LinkExchange
  class Sending
    TAKEN = 16

    def initialize(exchange)
      @exchange = exchange
      @tenant = Current.tenant
    end

    def each(&block)
      return sent_from_file(&block) if @exchange.blob_id

      from = 0

      loop do
        chunks = Tenant.switch(@tenant) do
          LinkChunk.where(link_exchange_id: @exchange.id, seq: from...(from + TAKEN)).order(:seq).to_a
        end
        break if chunks.empty?

        chunks.each { |chunk| yield chunk.bytes }
        Tenant.switch(@tenant) { LinkChunk.where(id: chunks.map(&:id)).delete_all }
        from += chunks.size
      end
    end

    private

      def sent_from_file(&block)
        blob = Tenant.switch(@tenant) { @exchange.blob }
        blob.download(&block)
      end
  end
end
