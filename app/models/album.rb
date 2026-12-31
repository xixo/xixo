class Album
  MOST = 2000
  TRACKS = 1000
  SINGLES = "singles".freeze
  VARIOUS = "Various Artists".freeze
  BY = <<~SQL.squish.freeze
    CASE WHEN count(DISTINCT lower(coalesce(tracks.album_artist, tracks.artist, ''))) > 1 THEN '#{VARIOUS}'
         ELSE min(coalesce(tracks.album_artist, tracks.artist)) END
  SQL

  attr_reader :key, :title, :artist, :track_count, :seconds, :cover_id, :detail, :added_at
  attr_accessor :cover, :played_at

  def self.heard_by(grant, limit: MOST)
    Track.heard_by(grant).where.not(album_key: nil).group(:album_key)
         .order(Arel.sql("lower(coalesce(#{BY}, '')), min(tracks.year) NULLS LAST, lower(min(tracks.album))"))
         .limit(limit.to_i.clamp(1, MOST))
         .pluck(:album_key, Arel.sql("min(tracks.album)"), Arel.sql(BY),
                Arel.sql("min(tracks.year)"), Arel.sql("count(*)"), Arel.sql("sum(tracks.seconds)"), Arel.sql("min(tracks.feed_id)"),
                Arel.sql("max(tracks.created_at)"))
         .map { |row| new(*row) }
         .then { |albums| covered(played(detailed(albums), grant) + [ singles(grant) ].compact, grant) }
  end

  def self.played(albums, grant)
    subject = grant&.speaks_for
    return albums if subject.blank? || albums.empty?

    last = Play.of(subject).joins("JOIN tracks ON tracks.feed_id = plays.feed_id")
               .where(tracks: { album_key: albums.map(&:key) }).group("tracks.album_key").maximum(:started_at)
    albums.each { |album| album.played_at = last[album.key] }
  end

  def self.covered(albums, grant)
    feeds = Feed.readable_by(grant).where(id: albums.map(&:cover_id)).includes(:references).index_by(&:id)
    albums.each { |album| album.cover = feeds[album.cover_id] }
  end

  def self.detailed(albums)
    held = AlbumDetail.found.where(album_key: albums.map(&:key))
                      .select(:id, :album_key, :year, :source_id, :updated_at, "cover IS NOT NULL AS covered").index_by(&:album_key)
    albums.each { |album| album.detail = held[album.key] }
  end

  def self.singles(grant)
    loose = Track.heard_by(grant).where(album_key: nil)
    count = loose.count
    return nil if count.zero?

    new(SINGLES, "Singles", nil, nil, count, loose.sum(:seconds), loose.minimum(:feed_id))
  end

  def self.find(key, grant)
    return covered([ singles(grant) ].compact, grant).first if key == SINGLES

    heard = Track.heard_by(grant).on(key)
    first = heard.in_order.first
    return nil if first.nil?

    covered(played(detailed([ new(key, first.album, heard.pick(Arel.sql(BY)), heard.minimum(:year), heard.count, heard.sum(:seconds),
                                  first.feed_id, heard.maximum(:created_at)) ]), grant), grant).first
  end

  def self.cover(key, grant)
    return nil if key == SINGLES || !Track.heard_by(grant).on(key).exists?

    AlbumDetail.found.where.not(cover: nil).find_by(album_key: key)
  end

  def initialize(key, title, artist, year, track_count, seconds, cover_id, added_at = nil)
    @key = key
    @title = title
    @artist = artist
    @year = year
    @track_count = track_count
    @seconds = seconds
    @cover_id = cover_id
    @added_at = added_at
  end

  attr_writer :detail

  def year = @year || detail&.year

  def art_url
    "/albums/#{key}/cover?v=#{detail.updated_at.to_i}" if detail&.covered
  end

  def tracks(grant, limit: TRACKS)
    heard = Track.heard_by(grant).includes(feed: :references).limit(limit.to_i.clamp(1, TRACKS))
    return heard.where(album_key: nil).order(Arel.sql("lower(tracks.artist) NULLS LAST, lower(tracks.title), tracks.id")) if key == SINGLES

    heard.on(key).in_order
  end
end
