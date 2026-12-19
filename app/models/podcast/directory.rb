class Podcast
  class Directory
    SEARCH = "https://itunes.apple.com/search".freeze
    MOST = 15
    MOST_TERM = 200
    MOST_BYTES = 2.megabytes
    WITHIN = 10
    KEPT_FOR = 1.hour
    COVER_BYTES = 2.megabytes
    COVER_TYPES = %w[image/jpeg image/png image/webp].freeze
    SIZED = %r{/\d+x\d+bb(?=\.\w+\z)}

    Show = Data.define(:title, :author, :address, :art_url, :podcast_id)

    class << self
      def find(term)
        said = term.to_s.squish.first(MOST_TERM)
        return [] if said.empty?

        listed = Rails.cache.fetch("podcast_directory/#{Podcast.digest(said.downcase)}", expires_in: KEPT_FOR) { asked(said) }
        held = Podcast.kept.where(url_digest: listed.map { |show| Podcast.digest(show[:address]) }).pluck(:url_digest, :id).to_h

        listed.map do |show|
          Show.new(title: show[:title], author: show[:author], address: show[:address],
                   art_url: show[:art] && "/podcasts/found/#{signer.generate(show[:art])}/cover",
                   podcast_id: held[Podcast.digest(show[:address])])
        end
      end

      def cover(token)
        address = signer.verified(token) or return nil
        got = Download.of(address, max_bytes: COVER_BYTES, within: WITHIN)

        CastLink::Cover.new(body: got.bytes, type: got.content_type) if COVER_TYPES.include?(got.content_type)
      rescue Download::Failed
        nil
      end

      private

        def signer = @signer ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key("podcast_directory"), url_safe: true, serializer: JSON)

        def asked(said)
          query = { media: "podcast", limit: MOST, term: said }.to_query
          held = JSON.parse(Download.of("#{SEARCH}?#{query}", max_bytes: MOST_BYTES, within: WITHIN).bytes)

          Array(held["results"]).filter_map { |found| shown(found) }.uniq { |show| show[:address] }
        rescue JSON::ParserError
          raise Source::Unreadable, "Podcast search did not answer. Try again in a minute."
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
