class Episode
  class Stream
    WINDOW = 2.megabytes
    PROBE = 2.kilobytes
    WITHIN = 25.seconds
    KEPT_FOR = 2.hours

    def initialize(episode)
      @episode = episode
    end

    def size = found[:size]

    def content_type = found[:type]

    def filename
      "episode-#{episode.id}.#{MimeType::BY_EXTENSION.key(content_type) || 'mp3'}"
    end

    def read(span)
      part(span)
    rescue Download::Failed
      promised = size
      forget
      raise Download::Failed, "the episode changed while it was playing" if size != promised

      part(span)
    end

    def windows(span)
      first, *rest = span.step(WINDOW).map { |from| from..[ from + WINDOW - 1, span.end ].min }
      opening = read(first)

      Enumerator.new do |parts|
        parts << opening
        rest.each { |window| parts << read(window) }
      end
    end

    private

      attr_reader :episode

      def part(span)
        got = Download::Part.of(found[:url], from: span.begin, length: span.size, within: WITHIN)
        raise Download::Failed, "the episode changed while it was playing" if got.size != size

        got.bytes
      end

      def found
        @found ||= JSON.parse(sealer.decrypt(Rails.cache.fetch(key, expires_in: KEPT_FOR) { sealer.encrypt(located.to_json) }), symbolize_names: true)
      end

      def located
        got = Download::Part.of(episode.audio_url, from: 0, length: PROBE, within: WITHIN)

        { url: got.final_url, size: got.size, type: episode.sound(got.content_type) }
      end

      def forget
        Rails.cache.delete(key)
        @found = nil
      end

      def key = "episode_stream/#{episode.id}/#{Podcast.digest(episode.audio_url)}"

      def sealer = ActiveRecord::Encryption.encryptor
  end
end
