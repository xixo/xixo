class Listening
  DAYS = [ 7, 30 ].freeze
  SHOWN = 10

  Played = Data.define(:plays, :feed, :episode)

  attr_reader :days

  def initialize(grant, days: 7)
    @grant = grant
    @days = DAYS.include?(days.to_i) ? days.to_i : DAYS.first
    @since = @days.days.ago
  end

  def plays = played.count
  def seconds = played.sum(:seconds).to_f
  def added = Feed.readable_by(@grant).where(type: Feed::FILE, created_at: @since..).count

  def recent
    mine.order(started_at: :desc, id: :desc).limit(SHOWN).includes(:feed, :episode)
  end

  def most_played
    counted = played.group(:feed_id, :episode_id).order(Arel.sql("COUNT(*) DESC"), Arel.sql("MAX(started_at) DESC"))
                    .limit(SHOWN).count
    feeds = Feed.readable_by(@grant).where(id: counted.keys.map(&:first).compact).index_by(&:id)
    episodes = Episode.where(id: counted.keys.map(&:last).compact).index_by(&:id)

    counted.filter_map do |(feed_id, episode_id), plays|
      feed = feeds[feed_id]
      episode = episodes[episode_id]
      Played.new(plays: plays, feed: feed, episode: episode) if feed || episode
    end
  end

  private

    def mine = Play.of(@grant.speaks_for)
    def played = mine.since(@since)
end
