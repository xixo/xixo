class Segments
  class Unplayable < StandardError; end
  class Direct < StandardError; end

  CUT = %w[video/x-matroska video/x-msvideo video/avi video/x-ms-wmv video/x-flv].freeze
  PICTURES = %w[h264].freeze
  SOUNDS = %w[aac ac3 eac3 mp3].freeze
  PLAIN_SOUNDS = %w[aac mp3].freeze
  PIXELS = %w[yuv420p yuvj420p].freeze
  UNTIMED = %w[video/x-msvideo video/avi].freeze
  PROBE = 3
  SIZES = { 720 => 3_300_000, 480 => 1_800_000, 360 => 1_000_000 }.freeze
  FULL = "full".freeze
  ROOM = 0.8
  CONVERTED_HEIGHT = 1080
  CONVERTED_RATE = 8_000_000
  TAIL = 1.0
  SHORTEST = 6.0
  LONGEST = 60.0
  CONVERTED = 10.0
  COPY = "copy".freeze
  H264 = "h264".freeze
  BEFORE = 0.0005
  KEPT = 30.days
  TYPE = "application/vnd.apple.mpegurl".freeze
  SEGMENT = "video/mp2t".freeze

  attr_reader :reference

  def self.cuts?(reference)
    return false unless reference.role == Reference::ORIGINAL && reference.resource.cuts?

    CUT.include?(reference.content_type) || (MimeType.video?(reference.content_type) && reference.resource.sizes?)
  end

  def self.size(named)
    return nil if named.blank?
    return FULL if named.to_s == FULL

    SIZES.keys.find { |height| height.to_s == named.to_s } or raise Direct, "This video has no size #{named}."
  end

  def initialize(reference, plain: false, size: nil)
    @reference = reference
    @plain = plain
    @size = size
  end

  def direct?
    return true if @size.is_a?(Integer) && !reference.resource.sizes?
    return false if CUT.include?(reference.content_type)

    picture != COPY || sizes.empty?
  rescue Unplayable, Resource::Failed
    true
  end

  def choices?
    @size.nil? && sizes.any?
  end

  def sizes
    @sizes ||= begin
      height = found["height"].to_i

      reference.resource.sizes? ? SIZES.select { |size, rate| size < height && rate < ROOM * rate_in_full }.keys : []
    end
  end

  def master(&named)
    named ||= ->(size) { "stream?size=#{size}#{"&plain=1" if @plain}" }
    first, *rest = sizes

    lines = [ "#EXTM3U", "#EXT-X-VERSION:3" ]
    [ first, FULL, *rest ].compact.each do |size|
      lines << "#EXT-X-STREAM-INF:#{[ "BANDWIDTH=#{rate_of(size)}", shape(size) ].compact.join(",")}" << named.call(size)
    end

    lines.join("\n") + "\n"
  end

  def playlist(&named)
    parts = spans
    named ||= ->(index) { "stream?part=#{index}#{"&size=#{@size}" if @size}#{"&plain=1" if @plain}" }

    lines = [ "#EXTM3U", "#EXT-X-VERSION:3", "#EXT-X-PLAYLIST-TYPE:VOD", "#EXT-X-MEDIA-SEQUENCE:0",
              "#EXT-X-TARGETDURATION:#{parts.map { |from, to| to - from }.max.round}" ]

    parts.each_with_index do |(from, to), index|
      lines << format("#EXTINF:%.3f,", to - from) << named.call(index)
    end

    (lines << "#EXT-X-ENDLIST").join("\n") + "\n"
  end

  def segment(index)
    from, to = spans.fetch(index) { raise Unplayable, "This video has no part #{index}." }

    chunks = reference.resource.reading do
      reference.resource.cut(reference.locator, from: from, to: to, audio: sound, track: track,
                                                video: height ? H264 : picture, height: height)
    end

    Part.new(chunks, missing: "#{reference.resource.key}: xixo link sent nothing for part #{index}")
  end

  def spans
    @spans ||= begin
      held = found
      converted = picture == H264

      duration = held["duration"].to_f
      raise Unplayable, "xixo could not tell how long this video is." unless duration.positive?

      start = [ held["start"].to_f, 0.0 ].max
      finish = start + duration

      boundaries = [ start ]
      Array(held["keyframes"]).map(&:to_f).each do |at|
        boundaries << at - BEFORE if at - BEFORE >= boundaries.last + SHORTEST && at < finish
      end
      boundaries.pop if boundaries.size > 1 && finish - boundaries.last < TAIL
      boundaries << finish

      parts = boundaries.each_cons(2).to_a
      parts = parts.flat_map { |from, to| evenly(from, to) } if converted
      raise Unplayable, "This video has too few keyframes to play in parts." if parts.any? { |from, to| to - from > LONGEST }

      parts
    end
  end

  private

    def found
      @found ||= Rails.cache.fetch(indexed_as, expires_in: KEPT) do
        held = reference.resource.reading { reference.resource.keyframes(reference.locator) }

        held.slice("start", "duration", "video", "audio", "track", "pixels", "keyframes", "width", "height", "rate")
      end
    end

    def indexed_as
      [ "segments", PROBE, reference.id, reference.size, reference.changed_at&.to_i, reference.resource.sizes? ]
    end

    def picture
      @picture ||= begin
        codec = found["video"].to_s
        pixels = found["pixels"].to_s
        raise Unplayable, "This file has no picture to play." if codec.empty?

        if PICTURES.include?(codec) && (pixels.empty? || PIXELS.include?(pixels)) && !UNTIMED.include?(reference.content_type)
          COPY
        elsif reference.resource.converts?
          H264
        else
          raise Unplayable, "A phone cannot play this video's picture as it is: #{[ codec, pixels.presence ].compact.join(" ")}. " \
                            "The machine that holds it converts the picture to H.264 once its xixo link is up to date."
        end
      end
    end

    def evenly(from, to)
      pieces = ((to - from) / CONVERTED).ceil.clamp(1..)
      edges = (0..pieces).map { |index| index == pieces ? to : from + (to - from) * index / pieces }

      edges.each_cons(2).to_a
    end

    def track
      found["track"].to_i
    end

    def sound
      (@plain || height ? PLAIN_SOUNDS : SOUNDS).include?(found["audio"].to_s) ? "copy" : "aac"
    end

    def height
      @size if @size.is_a?(Integer)
    end

    def rate_in_full
      said = found["rate"].to_i
      said = (reference.size.to_i * 8 / found["duration"].to_f).round if said <= 0 && found["duration"].to_f.positive?

      picture == H264 ? [ said, CONVERTED_RATE ].max : said
    end

    def rate_of(size)
      size == FULL ? rate_in_full : SIZES.fetch(size)
    end

    def shape(size)
      wide, high = found["width"].to_i, found["height"].to_i
      return nil unless wide.positive? && high.positive?

      tall = size == FULL ? (picture == H264 ? [ high, CONVERTED_HEIGHT ].min : high) : size

      "RESOLUTION=#{(wide * tall / high.to_f / 2).round * 2}x#{tall}"
    end
end
