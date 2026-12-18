class Track < ApplicationRecord
  include TenantScoped

  NUMBERED = /\A(?:(?<disc>\d)[-.])?(?<number>\d{1,3})(?:\s*[-._)]\s*|\s+)(?<title>\S.*)\z/
  MOST = 200
  CATCH_UP = 500

  belongs_to :feed

  validates :title, presence: true

  scope :heard_by, ->(grant) { joins(:feed).merge(Feed.readable_by(grant)) }
  scope :in_order, -> { order(Arel.sql("tracks.disc NULLS FIRST, tracks.number NULLS LAST, tracks.title, tracks.id")) }
  scope :on, ->(album_key) { where(album_key: album_key) }

  def self.file!(feed, analysis = feed.analysis)
    found = read(feed, analysis)
    return where(feed_id: feed.id).delete_all && nil if found.nil?

    track = find_or_initialize_by(feed_id: feed.id)
    kept = track.album_key == found[:album_key] ? track.slice(:number, :disc, :year).compact.symbolize_keys : {}
    track.update!(kept.merge(found.compact).reverse_merge(found))
    track
  end

  def self.read(feed, analysis)
    probe = analysis&.step_result("probe")
    return nil unless probe.is_a?(Hash)

    streams = Array(probe["streams"]).select { |stream| stream.is_a?(Hash) }
    return nil if streams.none? { |stream| stream["type"] == "audio" }
    return nil if streams.any? { |stream| stream["type"] == "video" && !Analyzer::Media::STILLS.include?(stream["codec"].to_s) }
    return nil if analysis.step_result("memo").is_a?(Hash)

    path = feed.references.filter_map(&:locator_key).first.to_s
    return nil if Recording.memo_path?(path)

    described(probe, path, feed)
  end

  def self.described(probe, path, feed)
    folders = path.split("/").reject(&:blank?)
    file = File.basename(folders.pop.to_s, ".*")
    named = NUMBERED.match(file)
    tagged = probe["album"].present? || probe["artist"].present? || probe["album_artist"].present?
    return nil unless tagged || (named && folders.any?)

    album = said(probe["album"]) || (named && said(folders.last))
    by = said(probe["album_artist"]) || (probe["album"].blank? && named && said(folders[-2])) || nil
    artist = said(probe["artist"]) || by

    {
      title: said(probe["title"]) || said(named ? named[:title] : file) || said(feed.title) || "Untitled",
      artist: artist,
      album: album,
      album_artist: by,
      album_key: key(album, by || artist),
      number: counted(probe["track"]) || named&.[](:number)&.to_i,
      disc: counted(probe["disc"]) || named&.[](:disc)&.to_i,
      year: probe["date"].to_s[/\b(1[5-9]|20)\d\d\b/]&.to_i,
      genre: said(probe["genre"]),
      seconds: probe["duration"].is_a?(Numeric) ? probe["duration"].to_f : nil
    }
  end

  def self.plain(value)
    value.to_s.unicode_normalize(:nfkc).downcase.gsub(/[^[:alnum:]]+/, " ").squish
  end

  def self.said(value)
    value.to_s.squish.truncate(MOST).presence
  end

  def self.counted(value)
    found = value.to_s[/\A\s*(\d{1,4})/, 1]&.to_i
    found&.positive? ? found : nil
  end

  def self.key(album, artist)
    return nil if album.blank?

    Digest::SHA256.hexdigest([ album, artist ].map { |part| part.to_s.unicode_normalize(:nfkc).downcase.squish }.join("\u0000"))[0, 24]
  end

  def self.catch_up!
    waiting = Analysis.where(status: "done")
                      .where("analyses.steps #> '{probe,result}' ?| array['album', 'artist', 'album_artist']")
                      .where("NOT (analyses.steps ? 'memo')")
                      .where(<<~SQL.squish, Analyzer::Media::STILLS)
                        NOT EXISTS (
                          SELECT 1 FROM jsonb_array_elements(
                            CASE WHEN jsonb_typeof(analyses.steps #> '{probe,result,streams}') = 'array'
                                 THEN analyses.steps #> '{probe,result,streams}' ELSE '[]'::jsonb END
                          ) AS stream
                          WHERE stream->>'type' = 'video' AND coalesce(stream->>'codec', '') NOT IN (?)
                        )
                      SQL
                      .where.not(feed_id: select(:feed_id))
                      .order(:id).limit(CATCH_UP).includes(feed: :references)

    waiting.count { |analysis| analysis.feed && file!(analysis.feed, analysis) }
  end
end
