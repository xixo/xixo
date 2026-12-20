require "nokogiri"

class Episode
  class Published
    MOST_BYTES = 10.megabytes
    WITHIN = 30
    TRANSCRIPTS = %w[text/vtt application/x-subrip application/srt application/json].freeze
    MOST_CHAPTERS = 300
    MOST_TITLE = 200
    FEWEST = 3
    STARTS_WITHIN = 15.minutes
    CUE = /\A(?:(\d+):)?(\d{1,2}):(\d{1,2})[.,](\d{1,3})\s*-->\s*(?:(\d+):)?(\d{1,2}):(\d{1,2})[.,](\d{1,3})/
    NOTED = /\A[\s\-–—•*(\[]*((?:\d{1,2}:)?\d{1,2}:\d{2})[)\]]*[\s\-–—:|.]*(\S.*)\z/
    MARKUP = /<[^>]*>/

    class << self
      def transcript(url, mime)
        body = body_of(url)
        json?(mime, body) ? spoken(JSON.parse(body)) : cues(body)
      rescue JSON::ParserError
        []
      end

      def chapters(url)
        held = JSON.parse(body_of(url))
        listed = held.is_a?(Hash) ? Array(held["chapters"]) : []

        ordered(listed.filter_map { |one| [ one["startTime"], one["title"] ] if one.is_a?(Hash) && one["toc"] != false })
      rescue JSON::ParserError
        []
      end

      def noted(words)
        found = words.to_s.lines.filter_map do |line|
          held = NOTED.match(line.strip)
          [ seconds(held[1]), held[2] ] if held
        end
        return [] if found.size < FEWEST || found.first.first > STARTS_WITHIN || found.each_cons(2).any? { |one, two| two.first <= one.first }

        ordered(found)
      end

      def ordered(pairs)
        pairs.filter_map { |at, title|
          said = title.to_s.squish.truncate(MOST_TITLE)
          { "at" => at.to_f, "title" => said } if at.is_a?(Numeric) && at >= 0 && said.present?
        }.uniq { |one| one["at"] }.sort_by { |one| one["at"] }.first(MOST_CHAPTERS)
      end

      def seconds(clock)
        clock.to_s.split(":").reduce(0.0) { |sum, part| (sum * 60) + part.to_f }
      end

      private

        def body_of(url)
          Download.of(url, max_bytes: MOST_BYTES, within: WITHIN).bytes.dup.force_encoding(Encoding::UTF_8).scrub.delete_prefix("\uFEFF")
        end

        def json?(mime, body)
          mime.to_s == "application/json" || body.lstrip.start_with?("{")
        end

        def spoken(held)
          Array(held.is_a?(Hash) ? held["segments"] : nil).filter_map do |one|
            next unless one.is_a?(Hash) && one["startTime"].is_a?(Numeric) && one["body"].present?

            at = one["startTime"].to_f
            Moment::Line.new(at: at, till: [ one["endTime"].to_f, at ].max, words: one["body"].to_s)
          end
        end

        def cues(body)
          body.gsub("\r\n", "\n").split(/\n{2,}/).filter_map do |block|
            lines = block.strip.lines.map(&:strip)
            place = lines.index { |line| CUE.match?(line) }
            next if place.nil?

            time = CUE.match(lines[place]).captures.map(&:to_i)
            said = lines.drop(place + 1).join(" ").gsub(MARKUP, "").strip
            at, till = time.each_slice(4).map { |hour, minute, second, part| (hour * 3600) + (minute * 60) + second + (part / 1000.0) }
            Moment::Line.new(at: at, till: [ till, at ].max, words: CGI.unescapeHTML(said)) if said.present?
          end
        end
    end
  end
end
