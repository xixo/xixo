class Resource
  class Musicbrainz < Resource
    include PoliteLookup

    MUSICBRAINZ = "musicbrainz".freeze
    PROVIDERS = [ MUSICBRAINZ ].freeze
    SERVER = "https://musicbrainz.org".freeze
    COVERS = "https://coverartarchive.org".freeze
    SPACING = 1.1
    SURE = 90
    CANDIDATES = 8
    MOST_TRACKS = 400
    VARIOUS = "various artists".freeze
    WIDER = 25
    JOINERS = %w[a an the and x vs with feat featuring].freeze
    MBID = /\A[0-9a-f-]{36}\z/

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

      def pick(candidates, album:, artist:, tracks: nil)
        wanted = Track.plain(album)
        by = Track.plain(artist)

        fitting = Array(candidates).select do |held|
          next false unless held.is_a?(Hash)

          counted = tracks.present? && held["track-count"].to_i == tracks

          held["score"].to_i >= SURE && Track.plain(held["title"]) == wanted &&
            (by?(held, by, loosely: counted) || (by == VARIOUS && counted))
        end

        fitting.min_by do |held|
          [ tracks && held["track-count"].to_i == tracks ? 0 : 1, held["status"] == "Official" ? 0 : 1,
            held["date"].presence || "9999" ]
        end
      end

      def by?(held, by, loosely: false)
        names = credited(held).map { |name| Track.plain(name) }
        return true if names.include?(by)

        wanted = words(by)
        theirs = words(names.join(" "))
        return false if wanted.empty? || theirs.empty?

        fewer, more = [ wanted, theirs ].sort_by(&:size)
        fewer == more || (loosely && fewer.size >= 2 && fewer.subset?(more))
      end

      def words(plain)
        plain.split.to_set - JOINERS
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
      release(album: album, artist: artist)&.except(:cover, :cover_asked) || { found: false }
    end

    def release(album:, artist:, tracks: nil)
      title = album.to_s.squish
      by = artist.to_s.squish
      raise ArgumentError, "#{key}: release needs an album and an artist" if title.empty? || by.empty?

      query = %(release:"#{quoted(title)}") + (Track.plain(by) == VARIOUS ? "" : %( AND artist:"#{quoted(by)}"))
      listed = asked("#{server_url}/ws/2/release", query: query, fmt: "json", limit: CANDIDATES)
      best = self.class.pick(listed["releases"], album: title, artist: by, tracks: tracks) || widely(title, by, tracks) or return nil

      described(asked("#{server_url}/ws/2/release/#{best['id']}", inc: "recordings+artist-credits+release-groups", fmt: "json"))
    end

    def cover_of(id)
      return nil unless fetches_covers? && id.to_s.match?(MBID)

      held = asked("#{server_url}/ws/2/release/#{id}", inc: "release-groups", fmt: "json")
      cover(held["id"], held.dig("release-group", "id"))
    end

    private

      def widely(title, by, tracks)
        return nil if Track.plain(by) == VARIOUS

        listed = asked("#{server_url}/ws/2/release", query: %(release:"#{quoted(title)}"), fmt: "json", limit: WIDER)
        self.class.pick(listed["releases"], album: title, artist: by, tracks: tracks)
      end

      def described(held, covers: fetches_covers?)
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
          cover_asked: covers,
          cover: covers ? cover(held["id"], held.dig("release-group", "id")) : nil
        }
      rescue Resource::Failed
        raise unless covers

        covers = false
        retry
      end

      def cover(id, group = nil)
        of("release", id) || of("release-group", group)
      end

      def of(kind, id)
        id.to_s.match?(MBID) ? picture("#{COVERS}/#{kind}/#{id}/front-500", missing: true) : nil
      end

      def quoted(said)
        said.gsub(/["\\]/) { |held| "\\#{held}" }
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
