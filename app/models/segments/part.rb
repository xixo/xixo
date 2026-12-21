class Segments
  class Part
    def initialize(chunks, missing:)
      @chunks = chunks
      @pulled = chunks.each
      @first = @pulled.next
    rescue StopIteration
      close
      raise Resource::Failed, missing
    rescue StandardError
      close
      raise
    end

    def each
      yield @first
      loop { yield @pulled.next }
    ensure
      close
    end

    def close
      @chunks.close if @chunks.respond_to?(:close)
    end
  end
end
