class AppReport
  APPS = { "web" => "web app", "ios" => "phone app" }.freeze
  MOST_SENT = 20
  MOST_BYTES = 128.kilobytes
  MOST_AN_HOUR = 100
  MOST_FRAMES = 20
  MOST_TIMES = 1_000
  LONGEST = 2_000
  OLDEST = 30.days
  UNNAMED = "Error".freeze
  NAME = /\A[A-Za-z_][\w.:]{0,79}\z/
  VERSION = /\A[\w.+-]{1,40}\z/
  ADDRESS = %r{\b[a-z][a-z0-9+.-]*://[^\s"'<>]+}i
  EMAIL = /[^\s@<>"']+@[^\s@<>"']+/
  SCREEN_PART = /\A(?::[a-z]+|[a-z][a-z-]{0,30}|\*)\z/i
  OURS = %r{\A(?:app/javascript|web/src|ios)/}

  class << self
    def take!(reports, grant:)
      return 0 if grant.agent? || grant.claims.act.present?
      return 0 if reports.sum { |report| report.to_json.bytesize } > MOST_BYTES

      reports.first(MOST_SENT).first(room(grant, [ reports.size, MOST_SENT ].min)).count do |report|
        ProblemReport.receive(cleaned(report))
      end
    end

    def place_of(frame)
      return "" if frame.nil?

      [ frame["file"], (frame["line"] if frame["line"].to_i.positive?), ("in '#{frame['function']}'" if frame["function"].present?) ].compact.join(":")
    end

    def settled(held)
      stack = SourceMaps.resolve(held["stack"])
      place = place_of(stack.find { |frame| OURS.match?(frame["file"]) } || stack.first)

      held.merge("stack" => stack, "place" => place, "signature" => signature(held, place))
    end

    private

      def room(grant, count)
        key = [ "app_reports", Current.tenant.id, Digest::SHA256.hexdigest(grant.subject.to_s), Time.current.to_i / 3600 ].join(":")
        spent = Rails.cache.increment(key, count, expires_in: 1.hour)
        return count if spent.nil?

        (MOST_AN_HOUR - (spent - count)).clamp(0, count)
      end

      def cleaned(report)
        stack = Array(report[:stack]).first(MOST_FRAMES).filter_map { |frame| framed(frame) }
        now = Time.current
        last = (report[:last_at] || now).clamp(OLDEST.ago, now)
        held = {
          "tenant_id" => Current.tenant.id,
          "app" => report[:source],
          "error_class" => report[:error_class].to_s[NAME] || UNNAMED,
          "message" => said(report[:message]),
          "stack" => stack,
          "version" => report[:version].to_s[VERSION] || (SchemaRelease.version if report[:source] == "web"),
          "screen" => pattern(report[:screen]),
          "platform" => report[:platform].to_s.scrub.gsub(/[^\w .,()-]/, "").squish.truncate(80).presence,
          "ids" => {},
          "times" => report[:times].to_i.clamp(1, MOST_TIMES),
          "first_at" => (report[:first_at] || last).clamp(OLDEST.ago, last).utc.iso8601(3),
          "last_at" => last.utc.iso8601(3)
        }

        held.merge("signature" => signature(held, place_of(stack.first)))
      end

      def said(message)
        text = message.to_s.scrub.first(LONGEST).gsub(ADDRESS, "[address]").gsub(EMAIL, "[left out]")

        ProblemReport.cleaned(text).gsub(/-{3,}/, "--")
      end

      def framed(frame)
        file = frame[:file].to_s.scrub.first(LONGEST).sub(%r{\A[a-z][a-z0-9+.-]*://[^/]*}i, "").sub(/[?#].*\z/m, "")
        file = file.gsub(%r{[^\w./@-]}, "").delete_prefix("/").first(160)
        return if file.blank?

        { "file" => file, "line" => frame[:line].to_i.clamp(0, 10_000_000), "column" => frame[:column].to_i.clamp(0, 100_000_000),
          "function" => frame[:function].to_s.scrub.first(LONGEST).gsub(/[^\w.$<>#()\[\]: ]/, "").squish.first(120) }
      end

      def pattern(screen)
        return if screen.blank?

        parts = screen.to_s.scrub.first(200).sub(/[?#].*\z/m, "").split("/").compact_blank
        "/#{parts.map { |part| SCREEN_PART.match?(part) ? part : ':id' }.join('/')}"
      end

      def signature(held, place)
        Digest::SHA256.hexdigest([ "app", held["app"], held["error_class"], place.sub(ProblemReport::LINE, "") ].join("|")).first(32)
      end
  end
end
