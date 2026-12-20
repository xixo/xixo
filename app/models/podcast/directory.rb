class Podcast
  class Directory
    SEARCH = "https://itunes.apple.com/search".freeze
    LOOKUP = "https://itunes.apple.com/lookup".freeze
    TOP = "https://rss.marketingtools.apple.com/api/v2/%<country>s/podcasts/top/%<most>d/podcasts.json".freeze
    TOP_IN = "https://itunes.apple.com/%<country>s/rss/toppodcasts/limit=%<most>d/genre=%<category>s/json".freeze
    MOST_TOP = 50
    TOP_KEPT_FOR = 6.hours
    COUNTRIES = %w[ar at au be br ca ch de dk es fi fr gb ie in it jp kr mx nl no nz pl pt se sg us za].freeze
    HOME = "us".freeze
    CATEGORIES = {
      "1301" => "Arts", "1321" => "Business", "1303" => "Comedy", "1304" => "Education", "1483" => "Fiction",
      "1511" => "Government", "1512" => "Health & Fitness", "1487" => "History", "1305" => "Kids & Family",
      "1502" => "Leisure", "1310" => "Music", "1489" => "News", "1314" => "Religion & Spirituality",
      "1533" => "Science", "1324" => "Society & Culture", "1545" => "Sports", "1309" => "TV & Film",
      "1318" => "Technology", "1488" => "True Crime"
    }.freeze
    MOST = 15
    MOST_TERM = 200
    MOST_BYTES = 2.megabytes
    WITHIN = 10
    KEPT_FOR = 1.hour
    COVER_BYTES = 2.megabytes
    COVER_TYPES = %w[image/jpeg image/png image/webp].freeze
    SIZED = %r{/\d+x\d+bb(?=\.\w+\z)}

    Show = Data.define(:title, :author, :address, :art_url, :podcast_id)
    Category = Data.define(:id, :name)
    SORTED = CATEGORIES.map { |id, name| Category.new(id: id, name: name) }.sort_by(&:name).freeze

    class << self
      def find(term)
        said = term.to_s.squish.first(MOST_TERM)
        return [] if said.empty?

        shows(Rails.cache.fetch("podcast_directory/#{Podcast.digest(said.downcase)}", expires_in: KEPT_FOR) { asked(said) })
      end

      def top(country, category: nil)
        place = country.to_s.downcase
        place = HOME unless COUNTRIES.include?(place)
        kind = category.to_s.presence
        return [] if kind && !CATEGORIES.key?(kind)

        shows(Rails.cache.fetch("podcast_directory/top/#{place}/#{kind}", expires_in: TOP_KEPT_FOR) { ranked(place, kind) })
      end

      def categories = SORTED

      def cover(token)
        address = signer.verified(token) or return nil
        got = Download.of(address, max_bytes: COVER_BYTES, within: WITHIN)

        CastLink::Cover.new(body: got.bytes, type: got.content_type) if COVER_TYPES.include?(got.content_type)
      rescue Download::Failed
        nil
      end

      private

        def signer = @signer ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key("podcast_directory"), url_safe: true, serializer: JSON)

        def shows(listed)
          digests = listed.map { |show| Podcast.digest(show[:address]) }
          held = Podcast.kept.where(url_digest: digests).pluck(:url_digest, :id).to_h

          listed.zip(digests).map do |show, digest|
            Show.new(title: show[:title], author: show[:author], address: show[:address],
                     art_url: show[:art] && "/podcasts/found/#{signer.generate(show[:art])}/cover",
                     podcast_id: held[digest])
          end
        end

        def ranked(country, category)
          ids = category ? ids_in(country, category) : ids_of(country)
          raise Source::Unreadable, "The Apple Podcasts directory listed no shows." if ids.empty?

          query = { entity: "podcast", country: country, id: ids.join(",") }.to_query
          found = read("#{LOOKUP}?#{query}")["results"]
          by_id = Array(found).index_by { |show| show["collectionId"].to_s }

          ids.filter_map { |id| by_id[id] && shown(by_id[id]) }.uniq { |show| show[:address] }
        end

        def ids_of(country)
          listed = read(format(TOP, country: country, most: MOST_TOP)).dig("feed", "results")
          Array(listed).filter_map { |show| show["id"].to_s.presence if show.is_a?(Hash) }.grep(/\A\d+\z/)
        end

        def ids_in(country, category)
          listed = read(format(TOP_IN, country: country, most: MOST_TOP, category: category)).dig("feed", "entry")
          Array(listed).filter_map { |show| show.dig("id", "attributes", "im:id").to_s if show.is_a?(Hash) }.grep(/\A\d+\z/)
        end

        def read(address)
          held = JSON.parse(Download.of(address, max_bytes: MOST_BYTES, within: WITHIN).bytes)
          held.is_a?(Hash) ? held : {}
        rescue JSON::ParserError
          raise Source::Unreadable, "The Apple Podcasts directory did not answer."
        end

        def asked(said)
          query = { media: "podcast", limit: MOST, term: said }.to_query

          Array(read("#{SEARCH}?#{query}")["results"]).filter_map { |found| shown(found) }.uniq { |show| show[:address] }
        end

        def shown(found)
          title = found["collectionName"].to_s.squish.presence
          address = Source.settled(found["feedUrl"])
          art = found["artworkUrl600"].to_s.sub(SIZED, "/200x200bb").presence

          { title: title, author: found["artistName"].to_s.squish.presence, address: address, art: art } if title
        rescue Source::Unreadable
          nil
        end
    end
  end
end
