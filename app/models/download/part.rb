class Download
  class Part < Download
    Held = Data.define(:final_url, :content_type, :size, :bytes)

    CONTENT_RANGE = %r{\Abytes (\d+)-(\d+)/(\d+)\z}

    def self.of(url, from:, length:, within: nil)
      new(url, from: from, length: length, within: within).get
    end

    def initialize(url, from:, length:, within: nil)
      super(url, max_bytes: length, within: within)
      @from = from
      @length = length
    end

    private

      attr_reader :from, :length

      def get_for(uri)
        super.tap do |request|
          request["Accept-Encoding"] = "identity"
          request["Range"] = "bytes=#{from}-#{from + length - 1}"
        end
      end

      def took(uri, response)
        size = response.code == "206" ? ranged(uri, response) : whole(uri, response)
        wanted = [ length, size - from ].min
        bytes = first_bytes(response, wanted)
        raise Failed, "#{uri} stopped before the end" if bytes.bytesize < wanted

        Held.new(final_url: uri.to_s, content_type: response["content-type"].to_s.split(";").first.to_s.strip.downcase,
                 size: size, bytes: bytes)
      end

      def ranged(uri, response)
        match = CONTENT_RANGE.match(response["content-range"].to_s)
        raise Failed, "#{uri} answered with another part" unless match && match[1].to_i == from

        match[3].to_i
      end

      def whole(uri, response)
        size = response["content-length"].to_i
        raise Failed, "#{uri} does not send parts of a file" unless from.zero? && size.positive? && size <= length

        size
      end

      def first_bytes(response, wanted)
        held = +"".b
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        response.read_body do |chunk|
          held << chunk
          break if held.bytesize >= wanted
          raise Failed, "#{url} was still sending after #{within.to_i} seconds" if within && Process.clock_gettime(Process::CLOCK_MONOTONIC) - started > within
        end

        held.byteslice(0, wanted)
      end
  end
end
