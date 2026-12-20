class Episode < ApplicationRecord
  include TenantScoped

  MOST_BYTES = 1.gigabyte
  WITHIN = 1.hour
  GIVEN_UP_AFTER = 3.hours
  SHOWN = 50
  MOST_SHOWN = 10_000
  FOLDER = "Podcasts".freeze
  KEPT = %i[title description audio_url mime published_at transcript_url transcript_mime chapters_url].freeze
  UP_NEXT = 50
  NEW_FOR = 30.days
  STARTED_FOR = 60.days
  SHOW = "show".freeze
  XIXO = "xixo".freeze
  HEARD_IN_FULL = 14_400
  MOST_READS = 5
  READ_EVERY = 1.hour
  HEARD_EVERY = 6.hours
  SILENCE = 1.0
  BREATH = 0.25
  FILED = %r{\A#{FOLDER}/.*-(\d+)\.\w+\z}
  TAG = "podcast".freeze

  belongs_to :podcast
  belongs_to :feed, optional: true
  has_many :listens, dependent: :delete_all
  has_many :moments, class_name: "Episode::Moment", dependent: :delete_all

  encrypts :audio_url, :transcript_url, :chapters_url

  scope :newest_first, -> { order(Arel.sql("episodes.published_at DESC NULLS LAST"), id: :desc) }
  scope :saved, -> { where.not(feed_id: nil) }
  scope :saving, -> { where(feed_id: nil, requested_at: GIVEN_UP_AFTER.ago..) }

  scope :heard_by, ->(grant) { where(feed_id: nil).or(where(feed_id: Feed.readable_by(grant).select(:id))) }
  scope :unread, lambda {
    where(read_at: nil, read_tries: ...MOST_READS).where("episodes.read_tried_at IS NULL OR episodes.read_tried_at < ?", READ_EVERY.ago)
      .where("episodes.heard_by IS NOT NULL OR (episodes.transcript_url IS NOT NULL AND episodes.feed_id IS NOT NULL)")
  }

  def self.up_next(subject)
    mine = Listen.where(subject: subject.to_s)
    added = mine.where.not(added_at: nil)
    started = mine.where(finished_at: nil, seconds: 1.., updated_at: STARTED_FOR.ago..)
    fresh = where(podcast_id: Podcast.followed.select(:id), published_at: NEW_FOR.ago..)
            .where("episodes.published_at > (SELECT podcasts.followed_at FROM podcasts WHERE podcasts.id = episodes.podcast_id) - interval '7 days'")
            .where.not(id: mine.where.not(finished_at: nil).select(:episode_id))
    ranked = sanitize_sql_array([ "LEFT JOIN listens mine ON mine.episode_id = episodes.id AND mine.subject = ?", subject.to_s ])

    where(id: added.select(:episode_id)).or(where(id: started.select(:episode_id))).or(where(id: fresh.select(:id)))
      .joins(ranked)
      .order(Arel.sql("mine.added_at DESC NULLS LAST, (CASE WHEN mine.seconds >= 1 THEN mine.updated_at END) DESC NULLS LAST, " \
                      "episodes.published_at DESC NULLS LAST, episodes.id DESC"))
      .limit(UP_NEXT)
  end

  def self.of(feed)
    find_by(feed_id: feed.id) || feed.references.filter_map { |held| held.locator_key.to_s[FILED, 1] }.first.then { |id| id && find_by(id: id) }
  end

  def self.owed_a_hearing(listening:)
    missing = saved.joins(:feed).where.not(feed_id: Analysis.where("jsonb_exists(steps, ?)", TAG).select(:feed_id))
    wanted = listening ? missing.or(saved.joins(:feed).where("episodes.heard_by IS DISTINCT FROM ?", XIXO)) : missing

    wanted.where.not(feed_id: Analysis.where(created_at: HEARD_EVERY.ago..).or(Analysis.where(status: [ *Analysis::OPEN, Analysis::PARKED ])).select(:feed_id))
  end

  def self.keep!(podcast, entries)
    held = podcast.episodes.index_by(&:guid_digest)
    fresh = []

    entries.each do |entry|
      digest = Podcast.digest(entry.guid)
      episode = held[digest] || podcast.episodes.new(guid_digest: digest)
      fresh << digest if episode.new_record?
      episode.assign_attributes(entry.to_h.slice(*KEPT))
      episode.seconds ||= entry.seconds
      episode.chapters = entry.chapters if entry.chapters.any? && (episode.read_at.nil? || episode.chapters.empty?)
      episode.save! if episode.changed?
    end

    fresh
  end

  def state
    return placed? ? "saved" : "saving" if feed_id
    return "saving" if saving?

    error.present? ? "failed" : "listed"
  end

  def placed?
    feed.present? && feed.references.any? { |held| held.role == Reference::ORIGINAL }
  end

  def saving?
    feed_id.nil? && requested_at.present? && requested_at > GIVEN_UP_AFTER.ago
  end

  def save_audio!
    with_lock do
      return self if feed_id || saving?

      update!(requested_at: Time.current, error: nil)
    end

    SaveEpisodeJob.perform_later(tenant_id, id)
    self
  end

  def failed!(why)
    update!(requested_at: nil, error: why.to_s.truncate(250))
  end

  def fetch!
    return feed if feed_id

    Tempfile.create([ "episode", ".audio" ], binmode: true) do |file|
      got = Download.into(file, audio_url, max_bytes: MOST_BYTES, within: WITHIN)
      type = sound(got.content_type)
      landed = Intake.write!(path: path_for(type), body: file, mime: type, title: title)

      update!(feed: landed.feed, requested_at: nil, error: nil)
      place!(landed)
    end

    feed
  end

  def stream = Stream.new(self)

  def heard? = heard_by == XIXO

  def read? = read_at.present?

  def heard!(text)
    told!(Moment.stamped(text), by: XIXO)
  end

  def told!(lines, by:)
    Moment.replace!(self, lines)
    update!(heard_by: by, read_at: nil, read_tried_at: nil, read_tries: 0)
  end

  def trying_to_read!
    update!(read_tried_at: Time.current, read_tries: read_tries + 1)
  end

  def read_later!
    ReadEpisodeJob.perform_later(tenant_id, id) unless read?
  end

  def silences
    held = feed&.analysis&.step_result("signal")
    return [] unless held.is_a?(Hash)

    Array(held["silences"]).filter_map do |from, to|
      next unless from.is_a?(Numeric) && to.is_a?(Numeric) && to - from >= SILENCE

      { "from" => [ from, 0 ].max + BREATH, "to" => to - BREATH }
    end
  end

  def details
    {
      "show" => podcast.title, "episode" => title, "author" => podcast.author, "published" => published_at&.iso8601,
      "website" => podcast.website, "description" => description,
      "chapters" => chapters.map { |one| "#{Time.at(one['at']).utc.strftime('%H:%M:%S')} #{one['title']}" }.presence
    }.compact_blank
  end

  def sound(said)
    raise Podcast::Source::Unreadable, "The address answered with something that is not audio." if said.to_s.start_with?("text/", "image/", "video/")

    type = [ said, mime ].map(&:to_s).find { |named| MimeType.audio?(named) } || "audio/mpeg"
    CastLink::SPOKEN.fetch(type, type)
  end

  private

    def place!(landed)
      reference = Placement.new(landed.feed, analysis: landed.analysis).now!
      kept = reference&.settle!
      update!(feed: kept) if kept && kept.id != feed_id
    rescue Placement::Nowhere, Placement::Refused, Resource::Failed => e
      Rails.logger.warn("episode #{id} stays staged: #{e.class}: #{e.message.truncate(200)}")
    end

    def path_for(type)
      ending = MimeType::BY_EXTENSION.key(type) || "mp3"
      day = published_at&.strftime("%Y-%m-%d")
      name = [ day, title.parameterize.first(100).presence, id ].compact.join("-")

      "#{FOLDER}/#{podcast.title.parameterize.first(80).presence || "show-#{podcast_id}"}/#{name}.#{ending}"
    end
end
