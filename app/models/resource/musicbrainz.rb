require "net/http"
require "json"

class Resource
  class Musicbrainz < Resource
    include PublicFetch

    MUSICBRAINZ = "musicbrainz".freeze
    PROVIDERS = [ MUSICBRAINZ ].freeze
    SERVER = "https://musicbrainz.org".freeze
    COVERS = "https://coverartarchive.org".freeze
    AGENT = "xixo/1 ( https://github.com/xixo/xixo )".freeze
    SPACING = 1.1
    BUSY = /answered 503\z/
    TRIES = 3
    SURE = 90
    CANDIDATES = 8
    PICTURES = %w[image/jpeg image/png].freeze
    MOST_COVER = 2.megabytes
    MOST_TRACKS = 400
    VARIOUS = "various artists".freeze

    serves :music

    class << self
      def attaching
        {
          label: "Music details",
          blurb: "Fills in what your albums are missing: the year, track numbers, and a cover. xixo sends each " \
                 "album's title and artist to MusicBrainz, and fetches the cover from the Cover Art Archive. " \
                 "Attached for everyone, it looks up every album in the catalog, whoever the files belong to. " \
                 "Attached for you alone, it looks up the albums you can see. Tags in your files are kept, and " \
                 "no file is changed.",
          names: "A name for it",
          fields: [
            field("provider", "Provider", kind: "choice", value: MUSICBRAINZ,
                  options: [ { value: MUSICBRAINZ, label: "MusicBrainz" } ]),
            field("server_url", "Server", placeholder: SERVER,
                  help: "A MusicBrainz server. Left off, the public one, which allows one request a second."),
            field("covers", "Fetch album covers", kind: "boolean", value: "true",
                  help: "Asks the Cover Art Archive for the front cover of each album it matches.")
          ]
        }
      end

      def command_schema
        { release: { album: "string", artist: "string" } }
      end

      attr_writer :spacing

      def spacing
        @spacing || SPACING
      end

      def turn
        @turn ||= Mutex.new
      end

      def last_asked
        @last_asked ||= {}
      end

      def pick(candidates, album:, artist:, tracks: nil)
        wanted = Track.plain(album)
        by = Track.plain(artist)

        fitting = Array(candidates).select do |held|
          held.is_a?(Hash) && held["score"].to_i >= SURE && Track.plain(held["title"]) == wanted &&
            (credited(held).any? { |name| Track.plain(name) == by } ||
              (by == VARIOUS && tracks.present? && held["track-count"].to_i == tracks))
        end

        fitting.min_by do |held|
          [ tracks && held["track-count"].to_i == tracks ? 0 : 1, held["status"] == "Official" ? 0 : 1,
            held["date"].presence || "9999" ]
        end
      end

      def credited(held)
        Array(held["artist-credit"]).filter_map { |credit| credit.is_a?(Hash) ? credit["name"] || credit.dig("artist", "name") : nil }
      end
    end

    validate :it_names_a_provider
    validate :its_server_is_an_address

    def provider
      details.to_h["provider"].presence || MUSICBRAINZ
    end

    def server_url
      details.to_h["server_url"].presence&.chomp("/") || SERVER
    end

    def fetches_covers?
      ActiveModel::Type::Boolean.new.cast(details.to_h.fetch("covers", "true")) != false
    end

    def check!
      asked("#{server_url}/ws/2/release", query: %(release:"Kind of Blue"), fmt: "json", limit: 1)
      true
    end

    def command_release(album:, artist:)
      release(album: album, artist: artist)&.except(:cover) || { found: false }
    end

    def release(album:, artist:, tracks: nil)
      title = album.to_s.squish
      by = artist.to_s.squish
      raise ArgumentError, "#{key}: release needs an album and an artist" if title.empty? || by.empty?

      query = %(release:"#{quoted(title)}") + (Track.plain(by) == VARIOUS ? "" : %( AND artist:"#{quoted(by)}"))
      listed = asked("#{server_url}/ws/2/release", query: query, fmt: "json", limit: CANDIDATES)
      best = self.class.pick(listed["releases"], album: title, artist: by, tracks: tracks) or return nil

      described(asked("#{server_url}/ws/2/release/#{best['id']}", inc: "recordings+artist-credits+release-groups", fmt: "json"))
    end

    private

      def described(held)
        listed = Array(held["media"]).flat_map do |medium|
          Array(medium["tracks"]).filter_map do |track|
            next unless track.is_a?(Hash) && track["title"].present?

            { "disc" => medium["position"].to_i, "number" => track["position"].to_i, "title" => track["title"].to_s.truncate(Track::MOST),
              "seconds" => track["length"] ? (track["length"].to_f / 1000).round(1) : nil }.compact
          end
        end

        {
          id: held["id"].to_s,
          title: held["title"].to_s.truncate(Track::MOST),
          artist: self.class.credited(held).join(", ").truncate(Track::MOST).presence,
          year: (held.dig("release-group", "first-release-date").presence || held["date"]).to_s[/\A(1[5-9]|20)\d\d/]&.to_i,
          tracks: listed.first(MOST_TRACKS),
          cover: fetches_covers? ? cover(held["id"]) : nil
        }
      end

      def cover(id)
        return nil unless id.to_s.match?(/\A[0-9a-f-]{36}\z/)

        response = patiently(COVERS) do
          over_http("#{COVERS}/release/#{id}/front-500", redirects: 4) { |uri| Net::HTTP::Get.new(uri, "User-Agent" => AGENT) }
        end
        type = response["content-type"].to_s.split(";").first.to_s.strip.downcase
        body = response.body.to_s
        return nil unless PICTURES.include?(type) && body.bytesize.between?(1, MOST_COVER)

        { type: type, body: body }
      rescue Resource::Failed
        nil
      end

      def quoted(said)
        said.gsub(/["\\]/) { |held| "\\#{held}" }
      end

      def asked(address, params)
        response = patiently(address) do
          over_http("#{address}?#{URI.encode_www_form(params)}") do |uri|
            Net::HTTP::Get.new(uri, "Accept" => "application/json", "User-Agent" => AGENT)
          end
        end

        JSON.parse(response.body.to_s)
      rescue JSON::ParserError
        raise Resource::Unusable, "#{key}: #{provider} did not answer with JSON"
      end

      def patiently(address)
        tried = 0

        begin
          spaced(address)
          yield
        rescue Resource::Failed => e
          tried += 1
          raise unless e.message.match?(BUSY) && tried < TRIES

          sleep(self.class.spacing * 2 * tried)
          retry
        end
      end

      def spaced(address)
        host = URI.parse(address).host

        self.class.turn.synchronize do
          waited = self.class.last_asked[host]
          pause = waited ? self.class.spacing - (Process.clock_gettime(Process::CLOCK_MONOTONIC) - waited) : 0
          sleep(pause) if pause.positive?
          self.class.last_asked[host] = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        end
      end

      def it_names_a_provider
        errors.add(:details, "must name a provider: #{PROVIDERS.join(', ')}") unless PROVIDERS.include?(provider)
      end

      def its_server_is_an_address
        uri = URI.parse(server_url)
        errors.add(:details, "#{server_url} is not an http or https address") unless uri.is_a?(URI::HTTP) && uri.host.present?
      rescue URI::InvalidURIError
        errors.add(:details, "#{server_url} is not an address")
      end
  end
end
