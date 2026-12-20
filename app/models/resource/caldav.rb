class Resource
  class Caldav < Webdav
    CALENDAR = "text/calendar".freeze

    def self.attaching
      super.merge(
        label: "Calendars",
        blurb: "The events in a calendar on Nextcloud, Fastmail, or another server that offers CalDAV.",
        fields: super[:fields].map { |held|
          held[:name] == "url" ? held.merge(label: "Its calendar address", help: "Your calendar's settings list it as the CalDAV address.",
                                           placeholder: "https://cloud.example.com/remote.php/dav/calendars/you/") : held
        }
      )
    end

    def self.command_schema
      {
        list: { prefix: "string?", limit: "integer?" },
        get: { key: "string" },
        keep: { key: "string" }
      }
    end

    def mime_for(_entry)
      "text/calendar"
    end

    private

      def wanted?(entry)
        entry.content_type.to_s.start_with?(CALENDAR) || entry.path.to_s.downcase.end_with?(".ics")
      end
  end
end
