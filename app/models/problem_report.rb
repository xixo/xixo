class ProblemReport
  MOST_HELD = 200
  MOST_FROM_APPS = 50
  FROM_APPS = "app-".freeze
  MOST_TAKEN = 1_000
  MOST_MESSAGE = 300
  SHORT = 12
  TRIES = 50
  PLUMBING = %r{\A(?:lib/tenancy/|app/models/tenant\.rb|app/models/current\.rb)}
  SHORTEST_NAME = 4
  UNKNOWN = "The message is left out, since xixo could not tell which names it holds.".freeze
  TAKEN = "taken".freeze
  IDS = %i[feed_id analysis_id].freeze
  EXPECTED = %w[
    Analyzer::Failed Analyzer::Waiting Agent::Refused Grant::Denied LinkRequest::Refused Placement::Refused Tables::Refused
    Resource::Offline Resource::Refused Resource::Skipped Resource::Machine::Refusal
    Resource::Api::Gone Resource::Rss::Gone Resource::Web::Gone PublicFetch::Blocked Snapshot::Blocked Download::Blocked Download::TooBig
    MCP::Server::RequestHandlerError ActionController::Live::ClientDisconnected
  ].freeze

  SERVER_ERROR = 500
  QUOTED = /(?<!\w)(?<mark>["'`])(?<said>.*?)(?:\k<mark>|\z)(?!\w)/
  NAME = /\A[\w:#?!=@\[\]]{1,60}\z/
  PATH = %r{(?<![\w:/])/(?:[^\s/:"']+/)+[^\s:"',)]*}
  LINE = /:\d+(?::in)?/

  Entry = Data.define(:file, :held)

  class << self
    def write(error, source: nil, context: {})
      return if dir.nil? || expected?(error)

      keep(described(error, source, context))
    rescue StandardError => e
      Rails.logger.error("xixo could not write an error report: #{e.class}: #{e.message.truncate(200)}")
      nil
    end

    def receive(held)
      dir.present? && keep(held).present?
    rescue StandardError => e
      Rails.logger.error("xixo could not keep an app's error report: #{e.class}: #{e.message.truncate(200)}")
      false
    end

    def dir = Rails.configuration.xixo.problems

    def belongs!(error, tenant)
      return if error.frozen? || error.instance_variable_defined?(:@xixo_tenant_id)

      error.instance_variable_set(:@xixo_tenant_id, tenant.id)
    end

    def take!
      return [] if dir.nil? || !dir.directory?

      dir.glob("*.json").each { |path| set_aside(path) } if taken.glob("*.json").size < MOST_TAKEN

      taken.glob("*.json").sort.filter_map do |path|
        held = parsed(path.read)
        next path.delete && nil if held.nil?

        Entry.new(file: path, held: held)
      end
    end

    def message_of(error, names: [])
      cleaned(error.message, names: names)
    end

    def cleaned(text, names: [])
      said = text.to_s.scrub.delete("\0").lines.first.to_s.strip
      said = names.map(&:to_s).select { |name| name.length >= SHORTEST_NAME }.sort_by { |name| -name.length }.reduce(said) { |text, name| text.gsub(name, "the file") }
      said = Redaction.scrub(said)
      said = said.gsub(QUOTED) { NAME.match?(Regexp.last_match[:said]) ? Regexp.last_match[0] : "[left out]" }

      said.gsub(PATH, "[path]").truncate(MOST_MESSAGE)
    end

    def place_of(error)
      lines = Array(error.backtrace)
      ours = Rails.backtrace_cleaner.clean(lines).grep_v(PLUMBING)

      (ours.first || lines.first).to_s.delete_prefix("#{Rails.root}/")
    end

    private

      def expected?(error)
        return true if error.class.ancestors.any? { |held| EXPECTED.include?(held.name) }

        ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) < SERVER_ERROR
      end

      def described(error, source, context)
        place = place_of(error)
        now = Time.current.utc.iso8601(3)

        {
          "tenant_id" => tenant_id_of(error),
          "signature" => Digest::SHA256.hexdigest([ error.class.name, place.sub(LINE, "") ].join("|")).first(32),
          "error_class" => error.class.name,
          "message" => safely { message_of(error, names: context[:names]&.call.to_a) },
          "place" => place,
          "source" => source.to_s.presence,
          "version" => SchemaRelease.version,
          "ids" => context.slice(*IDS).compact.stringify_keys,
          "times" => 1,
          "first_at" => now,
          "last_at" => now
        }
      end

      def safely
        yield
      rescue StandardError
        UNKNOWN
      end

      def tenant_id_of(error)
        return error.instance_variable_get(:@xixo_tenant_id) if error.instance_variable_defined?(:@xixo_tenant_id)

        Current.tenant&.id
      end

      def keep(held)
        FileUtils.mkdir_p(taken, mode: 0o700)
        path = dir.join("#{FROM_APPS if held['app']}#{held['tenant_id'] || 'server'}-#{held['signature']}.json")
        return if !path.exist? && full?(app: held["app"].present?)

        TRIES.times { return path if added(path, held) }
        nil
      end

      def full?(app:)
        from_apps, own = dir.glob("*.json").partition { |path| path.basename.to_s.start_with?(FROM_APPS) }

        app ? from_apps.size >= MOST_FROM_APPS : own.size >= MOST_HELD - MOST_FROM_APPS
      end

      def added(path, held)
        locked(path, File::RDWR | File::CREAT) do |file|
          before = parsed(file.read)
          held = held.merge("times" => before["times"].to_i + held["times"], "first_at" => before["first_at"]) if before
          file.rewind
          file.truncate(0)
          file.write(JSON.generate(held))
          file.flush
        end
      end

      def set_aside(path)
        locked(path, File::RDWR) do |file|
          next if file.size.zero?

          File.rename(path, taken.join("#{path.basename('.json')}-#{SecureRandom.hex(SHORT)}.json"))
        end
      rescue Errno::ENOENT
        nil
      end

      def locked(path, mode)
        File.open(path, mode, 0o600) do |file|
          file.flock(File::LOCK_EX)
          return false unless same?(file, path)

          yield file
          true
        end
      end

      def same?(file, path)
        File.stat(path).ino == file.stat.ino
      rescue Errno::ENOENT
        false
      end

      def parsed(text)
        held = JSON.parse(text)
        held if held.is_a?(Hash) && held["signature"].present?
      rescue JSON::ParserError
        nil
      end

      def taken = dir.join(TAKEN)
  end
end
