class Track < ApplicationRecord
  include TenantScoped

  NUMBERED = /\A(?:(?<disc>\d)[-.])?(?<number>\d{1,3})(?:\s*[-._)]\s*|\s+)(?<title>\S.*)\z/
  DATED = /\A\d{2,4}[-._]\d{1,2}(?:\D|\z)/
  MOST = 200
  WORDS = 8
  FOUND = 50
  CATCH_UP = 500
  SCANS = 10
  TAGS = %w[album artist album_artist].freeze

  belongs_to :feed

  validates :title, presence: true

  scope :heard_by, ->(grant) { joins(:feed).merge(Feed.readable_by(grant)) }
  scope :in_order, -> { order(Arel.sql("tracks.disc NULLS FIRST, tracks.number NULLS LAST, tracks.title, tracks.id")) }
  scope :on, ->(album_key) { where(album_key: album_key) }
  scope :named_like, lambda { |said|
    words = said.to_s.squish.first(MOST).split.first(WORDS)
    next none if words.empty?

    words.reduce(all) do |found, word|
      like = "%#{sanitize_sql_like(word)}%"
      found.where("tracks.title ILIKE :like OR tracks.artist ILIKE :like OR tracks.album ILIKE :like OR tracks.album_artist ILIKE :like",
                  like: like)
    end
  }
  scope :by_artist, -> { order(Arel.sql("lower(coalesce(tracks.album_artist, tracks.artist, '')), lower(coalesce(tracks.album, '')), tracks.disc NULLS FIRST, tracks.number NULLS LAST, lower(tracks.title), tracks.id")) }

  def self.file!(feed, analysis = feed.analysis)
    found = read(feed, analysis)
    return where(feed_id: feed.id).delete_all && nil if found.nil?

    track = kept!(feed, found)
    AlbumDetail.fill_in!(track) if track.album_key && (track.number.nil? || track.year.nil?)
    track
  end

  def self.kept!(feed, found)
    tries = 0

    begin
      transaction(requires_new: true) do
        track = find_or_initialize_by(feed_id: feed.id)
        kept = track.album_key == found[:album_key] ? track.slice(:number, :disc, :year).compact.symbolize_keys : {}
        track.update!(kept.merge(found.compact).reverse_merge(found))
        track
      end
    rescue ActiveRecord::RecordNotUnique
      raise if (tries += 1) > 1

      retry
    end
  end

  def self.read(feed, analysis)
    return nil if Episode.exists?(feed_id: feed.id)

    probe = analysis&.step_result("probe")
    return nil unless probe.is_a?(Hash)

    streams = Array(probe["streams"]).select { |stream| stream.is_a?(Hash) }
    return nil if streams.none? { |stream| stream["type"] == "audio" }
    return nil if streams.any? { |stream| stream["type"] == "video" && !Analyzer::Media::STILLS.include?(stream["codec"].to_s) }
    return nil if analysis.step_result("memo").is_a?(Hash)

    original = held(feed)
    path = original&.locator_key.to_s
    return nil if Recording.memo_path?(path)

    described(probe, path, feed, shelved: original.present? && !original.resource.is_a?(Resource::Database))
  end

  def self.held(feed)
    originals = feed.references.select { |reference| reference.role == Reference::ORIGINAL && reference.locator_key.present? }
    originals.find { |reference| reference.gone_at.nil? } || originals.first
  end

  def self.described(probe, path, feed, shelved: true)
    folders = path.split("/").reject(&:blank?)
    file = File.basename(folders.pop.to_s, ".*")
    named = DATED.match?(file) ? nil : NUMBERED.match(file)
    tagged = TAGS.any? { |tag| probe[tag].present? }
    return nil unless tagged || (named && folders.size >= 2)

    album = said(probe["album"]) || (named && said(folders.last))
    by = said(probe["album_artist"]) || (probe["album"].blank? && named && said(folders[-2])) || nil
    artist = said(probe["artist"]) || by
    shelf = shelved && folders.any? ? "in:#{folders.join('/')}" : nil

    {
      title: said(probe["title"]) || said(named ? named[:title] : file) || said(feed.title) || "Untitled",
      artist: artist,
      album: album,
      album_artist: by,
      album_key: key(album, by || shelf || artist),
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

  def self.catch_up!(scans: SCANS)
    filed = 0
    after = 0

    scans.times do
      batch = waiting.where("analyses.id > ?", after).to_a
      break if batch.empty?

      after = batch.last.id
      filed += batch.count { |analysis| analysis.feed && file!(analysis.feed, analysis) }
      break if filed >= CATCH_UP
    end

    filed
  end

  def self.waiting
    streams = <<~SQL.squish
      jsonb_array_elements(
        CASE WHEN jsonb_typeof(analyses.steps #> '{probe,result,streams}') = 'array'
             THEN analyses.steps #> '{probe,result,streams}' ELSE '[]'::jsonb END
      ) AS stream
    SQL

    Analysis.where(status: "done")
            .where(TAGS.map { |tag| "coalesce(analyses.steps #>> '{probe,result,#{tag}}', '') <> ''" }.join(" OR "))
            .where("NOT (analyses.steps ? 'memo')")
            .where("EXISTS (SELECT 1 FROM #{streams} WHERE stream->>'type' = 'audio')")
            .where("NOT EXISTS (SELECT 1 FROM #{streams} WHERE stream->>'type' = 'video' AND coalesce(stream->>'codec', '') NOT IN (?))",
                   Analyzer::Media::STILLS)
            .where.not(feed_id: select(:feed_id))
            .where.not(feed_id: Episode.saved.select(:feed_id))
            .order(:id).limit(CATCH_UP).includes(feed: { references: :resource })
  end
end
