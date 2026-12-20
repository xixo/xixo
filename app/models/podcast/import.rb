require "nokogiri"

class Podcast
  class Import
    MOST_LETTERS = 2_000_000
    MOST_SHOWS = 500

    def initialize(opml)
      @opml = opml.to_s
    end

    def call
      raise Source::Unreadable, "That file is too large." if @opml.length > MOST_LETTERS

      shows = listed
      raise Source::Unreadable, "That file does not list any shows. Choose an OPML file." if shows.empty?

      shows.count { |address, title| followed!(address, title) }
    end

    private

      def listed
        page = Nokogiri::XML(@opml) { |config| config.recover.nonet }

        page.xpath("//*[local-name()='outline'][@xmlUrl]").first(MOST_SHOWS).filter_map { |outline| show(outline) }.uniq(&:first)
      end

      def show(outline)
        address = Source.settled(outline["xmlUrl"])
        title = (outline["title"].presence || outline["text"]).to_s.squish.truncate(Source::MOST_LINE).presence
        [ address, title || URI.parse(address).host ]
      rescue Source::Unreadable
        nil
      end

      def followed!(address, title)
        podcast = Podcast.find_or_initialize_by(url_digest: Podcast.digest(address))
        return false if podcast.following?

        podcast.title ||= title
        podcast.update!(url: address, followed_at: Time.current, next_check_at: Time.current)
        CheckPodcastJob.perform_later(podcast.tenant_id, podcast.id)
        true
      rescue ActiveRecord::RecordNotUnique
        false
      end
  end
end
