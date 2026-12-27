class Segments
  class Unplayable < StandardError; end

  CUT = %w[video/x-matroska video/x-msvideo video/avi video/x-ms-wmv video/x-flv].freeze
  PICTURES = %w[h264].freeze
  SOUNDS = %w[aac ac3 eac3 mp3].freeze
  PLAIN_SOUNDS = %w[aac mp3].freeze
  PIXELS = %w[yuv420p yuvj420p].freeze
  UNTIMED = %w[video/x-msvideo video/avi].freeze
  PROBE = 2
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
    reference.role == Reference::ORIGINAL && CUT.include?(reference.content_type) && reference.resource.cuts?
  end

  def initialize(reference, plain: false)
    @reference = reference
    @plain = plain
  end

  def playlist(&named)
    parts = spans
    named ||= ->(index) { "stream?part=#{index}#{"&plain=1" if @plain}" }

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
      reference.resource.cut(reference.locator, from: from, to: to, audio: sound, track: track, video: picture)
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
      @found ||= Rails.cache.fetch([ "segments", PROBE, reference.id, reference.size, reference.changed_at&.to_i ], expires_in: KEPT) do
        held = reference.resource.reading { reference.resource.keyframes(reference.locator) }

        held.slice("start", "duration", "video", "audio", "track", "pixels", "keyframes")
      end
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
      (@plain ? PLAIN_SOUNDS : SOUNDS).include?(found["audio"].to_s) ? "copy" : "aac"
    end
end
