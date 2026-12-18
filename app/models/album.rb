class Album
  MOST = 2000
  SINGLES = "singles".freeze

  attr_reader :key, :title, :artist, :track_count, :seconds, :cover_id, :detail

  def self.heard_by(grant, limit: MOST)
    Track.heard_by(grant).where.not(album_key: nil).group(:album_key)
         .order(Arel.sql("lower(min(coalesce(tracks.album_artist, tracks.artist, ''))), min(tracks.year) NULLS LAST, lower(min(tracks.album))"))
         .limit(limit.to_i.clamp(1, MOST))
         .pluck(:album_key, Arel.sql("min(tracks.album)"), Arel.sql("min(coalesce(tracks.album_artist, tracks.artist))"),
                Arel.sql("min(tracks.year)"), Arel.sql("count(*)"), Arel.sql("sum(tracks.seconds)"), Arel.sql("min(tracks.feed_id)"))
         .map { |row| new(*row) }
         .then { |albums| detailed(albums) + [ singles(grant) ].compact }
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
    return singles(grant) if key == SINGLES

    heard = Track.heard_by(grant).on(key)
    first = heard.in_order.first
    return nil if first.nil?

    detailed([ new(key, first.album, first.album_artist || first.artist, heard.minimum(:year), heard.count, heard.sum(:seconds),
                   first.feed_id) ]).first
  end

  def self.cover(key, grant)
    return nil if key == SINGLES || !Track.heard_by(grant).on(key).exists?

    AlbumDetail.found.where.not(cover: nil).find_by(album_key: key)
  end

  def initialize(key, title, artist, year, track_count, seconds, cover_id)
    @key = key
    @title = title
    @artist = artist
    @year = year
    @track_count = track_count
    @seconds = seconds
    @cover_id = cover_id
  end

  attr_writer :detail

  def year = @year || detail&.year

  def art_url
    "/albums/#{key}/cover?v=#{detail.updated_at.to_i}" if detail&.covered
  end

  def tracks(grant)
    heard = Track.heard_by(grant).includes(feed: :references)
    return heard.where(album_key: nil).order(Arel.sql("lower(tracks.artist) NULLS LAST, lower(tracks.title), tracks.id")) if key == SINGLES

    heard.on(key).in_order
  end
end
