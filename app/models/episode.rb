class Episode < ApplicationRecord
  include TenantScoped

  MOST_BYTES = 1.gigabyte
  WITHIN = 1.hour
  GIVEN_UP_AFTER = 3.hours
  SHOWN = 50
  MOST_SHOWN = 10_000
  FOLDER = "Podcasts".freeze
  KEPT = %i[title description audio_url mime published_at].freeze

  belongs_to :podcast
  belongs_to :feed, optional: true
  has_many :listens, dependent: :delete_all

  encrypts :audio_url

  scope :newest_first, -> { order(Arel.sql("episodes.published_at DESC NULLS LAST"), id: :desc) }
  scope :saved, -> { where.not(feed_id: nil) }
  scope :saving, -> { where(feed_id: nil, requested_at: GIVEN_UP_AFTER.ago..) }

  def self.keep!(podcast, entries)
    held = podcast.episodes.index_by(&:guid_digest)
    fresh = []

    entries.each do |entry|
      digest = Podcast.digest(entry.guid)
      episode = held[digest] || podcast.episodes.new(guid_digest: digest)
      fresh << digest if episode.new_record?
      episode.assign_attributes(entry.to_h.slice(*KEPT))
      episode.seconds ||= entry.seconds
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
