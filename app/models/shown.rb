class Shown
  MOST = 2000
  EPISODES = 2000
  LISTED = %i[id key kind title year summary genres cast directors runtime updated_at].freeze

  attr_reader :key, :kind, :name, :file_year, :count, :seconds, :feed_id
  attr_accessor :detail, :feed

  def self.listed(grant, kind:, limit: MOST)
    Video.seen_by(grant).where(kind: kind).group(:detail_key).limit(limit.to_i.clamp(1, MOST))
         .pluck(:detail_key, Arel.sql("min(videos.kind)"), Arel.sql("min(videos.name)"), Arel.sql("min(videos.year)"),
                Arel.sql("count(*)"), Arel.sql("sum(videos.seconds)"), Arel.sql("min(videos.feed_id)"))
         .map { |row| new(*row) }
         .then { |shown| filled(shown, grant) }
         .sort_by { |held| [ held.title.downcase.delete_prefix("the "), held.year || 0 ] }
  end

  def self.find(key, grant)
    listed = Video.seen_by(grant).where(detail_key: key.to_s)
    row = listed.pick(Arel.sql("min(videos.kind)"), Arel.sql("min(videos.name)"), Arel.sql("min(videos.year)"), Arel.sql("count(*)"),
                      Arel.sql("sum(videos.seconds)"), Arel.sql("min(videos.feed_id)"))
    return nil if row.nil? || row[3].to_i.zero?

    filled([ new(key.to_s, *row) ], grant).first
  end

  def self.filled(shown, grant)
    details = VideoDetail.found.where(key: shown.map(&:key)).select(*LISTED, "poster IS NOT NULL AS postered").index_by(&:key)
    feeds = Feed.readable_by(grant).where(id: shown.map(&:feed_id)).includes(:references).index_by(&:id)
    shown.each do |held|
      held.detail = details[held.key]
      held.feed = feeds[held.feed_id]
    end
  end

  def self.poster(key, grant)
    return nil unless Video.seen_by(grant).where(detail_key: key.to_s).exists?

    VideoDetail.found.where.not(poster: nil).find_by(key: key.to_s)
  end

  def initialize(key, kind, name, file_year, count, seconds, feed_id)
    @key = key
    @kind = kind
    @name = name
    @file_year = file_year
    @count = count
    @seconds = seconds
    @feed_id = feed_id
  end

  def title = detail&.title || name
  def year = detail&.year || file_year
  def summary = detail&.summary
  def genres = detail&.genres || []
  def directors = detail&.directors || []
  def runtime = detail&.runtime
  def found? = detail.present?

  def cast
    Array(detail&.cast).map { |person| { name: person["name"], as: person["as"] } }
  end

  def poster_url
    "/videos/#{key}/poster?v=#{detail.updated_at.to_i}" if detail&.postered
  end

  def episodes(grant, limit: EPISODES)
    held = VideoDetail.found.select(:id, :key, :source_id, :title, :episodes).find_by(key: key)
    Video.seen_by(grant).where(detail_key: key).includes(feed: :references)
         .order(:season, :episode, :id).limit(limit.to_i.clamp(1, EPISODES))
         .each { |video| video.detail = held if held }
  end
end
