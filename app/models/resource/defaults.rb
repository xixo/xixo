class Resource
  class Defaults
    Default = Data.define(:key, :name, :details, :does, :sends) do
      def klass = Resource.find_sti_class(key)
      def shared = klass.shared
      def held = shared.active.order(:id).first
      def on? = shared.active.exists?

      def state
        return "off" if held.nil?
        return "failing" if held.down?

        held.checked_at.nil? ? "waiting" : "working"
      end

      def attach!
        klass.create!(key: free_key, name: name, details: details)
      end

      def free_key
        taken = klass.where("key LIKE ?", "#{key}%").pluck(:key)

        [ key, *(2..).lazy.map { |count| "#{key}-#{count}" }.first(taken.size + 1) ].find { |named| taken.exclude?(named) }
      end
    end

    ALL = [
      Default.new(key: "web", name: "Snapshots", details: {},
                  does: "Keeps a copy of each web page you save.",
                  sends: "Your server opens the page, so the site sees your server's address."),
      Default.new(key: "curl", name: "Fetch a page", details: {},
                  does: "Lets an agent read a web page.",
                  sends: "Your server opens the page, so the site sees your server's address."),
      Default.new(key: "places", name: "Places", details: { "provider" => "openstreetmap", "photos" => "true" },
                  does: "Finds places and names where your photos were taken.",
                  sends: "Sends place searches and photo locations to OpenStreetMap."),
      Default.new(key: "weather", name: "Weather", details: { "provider" => "open-meteo", "units" => "metric" },
                  does: "Answers questions about the weather.",
                  sends: "Sends the place you ask about to Open-Meteo."),
      Default.new(key: "musicbrainz", name: "Music details", details: { "provider" => "musicbrainz", "covers" => "true" },
                  does: "Adds missing years, track numbers, and covers to your albums.",
                  sends: "Sends album titles and artists to MusicBrainz, and gets covers from the Cover Art Archive."),
      Default.new(key: "video-details", name: "Movie and TV details", details: { "provider" => "open", "posters" => "true" },
                  does: "Adds titles, years, summaries, cast, and posters to your movies and TV episodes.",
                  sends: "Sends show names to TVmaze, and movie titles and years to Wikidata and Wikipedia."),
      Default.new(key: "feedback", name: "Feedback", details: {},
                  does: "Keeps a note of each question xixo could not answer, and reviews them every week.",
                  sends: "Nothing leaves your server.")
    ].freeze

    class << self
      def find!(key)
        ALL.find { |default| default.key == key.to_s } || raise(Refused, "#{key} is not a default")
      end

      def offer!(tenant = Current.tenant)
        tenant.with_lock do
          fresh = ALL.reject { |default| tenant.defaults_offered.include?(default.key) }
          attached = fresh.reject { |default| default.shared.exists? || removed?(default) }.map(&:attach!)
          tenant.update!(defaults_offered: tenant.defaults_offered | fresh.map(&:key)) if fresh.any?

          attached
        end
      end

      def switch!(key, on)
        default = find!(key)

        Resource.transaction { on ? switch_on!(default) : switch_off!(default) }
        default
      end

      private

        def switch_on!(default)
          return if default.on?

          put_away = default.shared.where.not(archived_at: nil).order(archived_at: :desc).first
          return default.attach! if put_away.nil?

          put_away.bring_back || refuse!(put_away)
        end

        def switch_off!(default)
          default.shared.active.each { |resource| resource.put_away || refuse!(resource) }
        end

        def refuse!(resource)
          raise Refused, resource.errors.full_messages.to_sentence
        end

        def removed?(default)
          AuditEvent.where(action: "delete_resource", status: "ok")
                    .exists?([ "arguments ->> 'type' = ?", default.key ])
        end
    end
  end
end
