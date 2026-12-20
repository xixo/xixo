require "nokogiri"

class Podcast
  class Source
    class Unreadable < StandardError
      prepend Redaction::Message
    end

    MOST_BYTES = 30.megabytes
    MOST_ENTRIES = 3000
    MOST_LINE = 300
    MOST_WORDS = 5000
    MOST_NOTES = 40_000
    WITHIN = 60
    SCHEMES = %r{\A(?:feed|pcast|podcast|itpc)(?::(?=https?://)|://)}i
    APPLE = /\A(?:podcasts|itunes)\.apple\.com\z/
    APPLE_ID = %r{/id(\d{1,15})(?:\z|/)}
    LOOKUP = "https://itunes.apple.com/lookup?entity=podcast&id=".freeze
    UNSAFE = /[^\x21-\x7E]|["<>\\^`{|}\[\]]|%(?!\h\h)/
    ADVERTISED = 'link[rel~="alternate"][type="application/rss+xml"][href]'.freeze

    Found = Data.define(:url, :title, :author, :description, :website, :art, :entries)
    Entry = Data.define(:guid, :title, :description, :audio_url, :mime, :seconds, :published_at,
                        :transcript_url, :transcript_mime, :chapters_url, :chapters)

    class << self
      def at(address)
        url = settled(address)
        url = listed_by_apple(url) if APPLE.match?(URI.parse(url).host.to_s.downcase)
        body = body_of(url)
        held = advertised(body, url)

        held ? read(body_of(held), held) : read(body, url)
      end

      def feed(url)
        read(body_of(url), url)
      end

      def settled(address)
        said = address.to_s.strip
        raise Unreadable, "Enter the address of a show." if said.empty?

        plain = said.match?(SCHEMES) ? said.sub(SCHEMES, "") : said
        plain = "https://#{plain}" unless plain.match?(%r{\Ahttps?://}i)
        uri = URI.parse(plain)
        raise Unreadable, "That is not a web address." unless uri.is_a?(URI::HTTP) && uri.host.to_s.include?(".")

        uri.to_s
      rescue URI::InvalidURIError
        raise Unreadable, "That is not a web address."
      end

      private

        def listed_by_apple(url)
          id = URI.parse(url).path.to_s[APPLE_ID, 1]
          raise Unreadable, "That Apple link does not name a show." if id.nil?

          held = JSON.parse(body_of("#{LOOKUP}#{id}"))
          found = Array(held["results"]).first.to_h["feedUrl"].to_s
          raise Unreadable, "Apple does not share a feed for that show." if found.empty?

          settled(found)
        rescue JSON::ParserError
          raise Unreadable, "Apple did not answer with a show."
        end

        def body_of(url)
          Download.of(url, max_bytes: MOST_BYTES, within: WITHIN).bytes
        end

        def advertised(body, url)
          return nil unless body.byteslice(0, 2048).match?(/<(?:!doctype\s+html|html)\b/in)

          link = Nokogiri::HTML(body).at_css(ADVERTISED)
          raise Unreadable, "That page does not link to a podcast feed." if link.nil?

          URI.join(url, link["href"].strip).to_s
        rescue URI::Error
          raise Unreadable, "That page does not link to a podcast feed."
        end

        def read(body, url)
          channel = Nokogiri::XML(body) { |config| config.recover.nonet }.at_xpath("/*/*[local-name()='channel']")
          entries = channel ? channel.xpath("./*[local-name()='item']").first(MOST_ENTRIES).filter_map { |item| entry(item) } : []
          raise Unreadable, "That address is not a podcast feed." if entries.empty?

          Found.new(
            url: url,
            title: line(text(channel, "title")) || URI.parse(url).host,
            author: line(text(channel, "author")),
            description: words(text(channel, "description") || text(channel, "summary")),
            website: web(text(channel, "link")),
            art: web(channel.at_xpath("./*[local-name()='image']/@href")&.value) ||
              web(channel.at_xpath("./*[local-name()='image']/*[local-name()='url']")&.text),
            entries: entries.uniq(&:guid)
          )
        end

        def entry(item)
          enclosure = item.xpath("./*[local-name()='enclosure']").find { |held| audio(held) }
          return nil if enclosure.nil?

          audio_url = web(enclosure["url"])
          return nil if audio_url.nil?

          about = words(text(item, "description") || text(item, "encoded") || text(item, "summary"), most: MOST_NOTES)
          told = transcript(item)

          Entry.new(
            guid: text(item, "guid") || audio_url,
            title: line(text(item, "title")) || "Untitled",
            description: about&.truncate(MOST_WORDS),
            audio_url: audio_url,
            mime: audio(enclosure),
            seconds: lasting(text(item, "duration")),
            published_at: moment(text(item, "pubDate")),
            transcript_url: told && web(told["url"]),
            transcript_mime: told && told["type"].to_s.downcase,
            chapters_url: web(item.at_xpath("./*[local-name()='chapters'][@url]/@url")&.value),
            chapters: chaptered(item, about)
          )
        end

        def transcript(item)
          held = item.xpath("./*[local-name()='transcript'][@url]")
          Episode::Published::TRANSCRIPTS.lazy.filter_map { |type| held.find { |one| one["type"].to_s.downcase == type } }.first
        end

        def chaptered(item, about)
          inside = item.xpath("./*[local-name()='chapters']/*[local-name()='chapter'][@start]").map { |one|
            [ Episode::Published.seconds(one["start"]), one["title"] ]
          }

          inside.any? ? Episode::Published.ordered(inside) : Episode::Published.noted(about)
        end

        def audio(enclosure)
          said = enclosure["type"].to_s.split(";").first.to_s.strip.downcase
          return said if MimeType.audio?(said)
          return nil if MimeType.video?(said)

          guessed = MimeType.for_filename(URI.parse(escaped(enclosure["url"])).path.to_s)
          guessed if MimeType.audio?(guessed)
        rescue URI::InvalidURIError
          nil
        end

        def text(node, name)
          node.xpath("./*[local-name()='#{name}']").map { |held| held.text.strip }.find(&:present?)
        end

        def web(value)
          uri = URI.parse(escaped(value))
          uri.to_s if uri.is_a?(URI::HTTP) && uri.host.present?
        rescue URI::InvalidURIError
          nil
        end

        def escaped(value)
          value.to_s.strip.gsub(UNSAFE) { |found| found.bytes.map { |byte| format("%%%02X", byte) }.join }
        end

        def line(value)
          value.to_s.squish.truncate(MOST_LINE).presence
        end

        def words(value, most: MOST_WORDS)
          return nil if value.blank?

          page = Nokogiri::HTML.fragment(value)
          page.css("script, style").remove
          page.css("br, p, div, li").each { |held| held.add_next_sibling("\n") }
          page.text.gsub(/[^\S\n]+/, " ").gsub(/ ?\n ?/, "\n").gsub(/\n{3,}/, "\n\n").strip.truncate(most).presence
        end

        def lasting(value)
          parts = value.to_s.strip.split(":")
          return nil if parts.empty? || parts.size > 3 || parts.any? { |part| !part.match?(/\A\d{1,6}(?:\.\d+)?\z/) }

          total = parts.reduce(0.0) { |sum, part| (sum * 60) + part.to_f }
          total.positive? ? total : nil
        end

        def moment(value)
          value.present? ? Time.zone.parse(value) : nil
        rescue ArgumentError
          nil
        end
    end
  end
end
