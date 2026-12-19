class Podcast < ApplicationRecord
  include TenantScoped

  CHECKED_EVERY = 1.hour
  LEFT_AFTER = 30.days
  SAVED_PER_CHECK = 5
  ART_EDGE = 800
  ART_BYTES = 15.megabytes
  ART_PIXELS = 50_000_000
  ART_TYPE = "image/jpeg".freeze

  has_many :episodes, dependent: :delete_all

  encrypts :url, :art_source

  validates :title, :url, :url_digest, presence: true

  scope :listed, -> { select(column_names - %w[art]) }
  scope :followed, -> { where.not(followed_at: nil) }
  scope :kept, -> { followed.or(where(id: Episode.saved.select(:podcast_id))).or(where(id: Episode.saving.select(:podcast_id))) }
  scope :passed_by, -> { where.not(id: kept.select(:id)).where(checked_at: ..LEFT_AFTER.ago) }
  scope :due, -> { followed.where(next_check_at: ..Time.current) }
  scope :by_title, -> { order(Arel.sql("lower(podcasts.title)"), :id) }

  def self.follow!(address)
    open!(address, following: true)
  end

  def self.open!(address, following: false)
    found = Source.at(address)
    tries = 0

    begin
      podcast = find_or_initialize_by(url_digest: digest(found.url))
      podcast.followed_at ||= Time.current if following
      podcast.keep!(found)
      podcast
    rescue ActiveRecord::RecordNotUnique
      raise if (tries += 1) > 1

      retry
    end
  end

  def self.cover(id)
    held = where.not(art: nil).where(id: id).pick(:art)

    CastLink::Cover.new(body: held, type: ART_TYPE) if held
  end

  def self.told(error)
    case error
    when Source::Unreadable, Intake::Unusable then error.message.truncate(250)
    when Download::Blocked then "That address is not a public one."
    when Download::TooBig then "The file at that address is too large."
    else
      code = error.message[/ answered (\d{3})\b/, 1]
      code ? "The address answered with error #{code}." : "The address did not answer."
    end
  end

  def self.digest(value)
    Digest::SHA256.hexdigest(value.to_s)
  end

  def following? = followed_at.present?

  def kept? = following? || episodes.saved.exists? || episodes.saving.exists?

  def follow!
    update!(followed_at: followed_at || Time.current)
    check!
    self
  end

  def unfollow!
    update!(followed_at: nil, next_check_at: nil, error: nil)
  end

  def check!
    keep!(Source.feed(url))
  rescue Source::Unreadable, Download::Failed => e
    update!(checked_at: Time.current, next_check_at: CHECKED_EVERY.from_now, error: self.class.told(e))
  end

  def keep!(found)
    first = new_record?
    fresh = []

    transaction do
      update!(url: found.url, title: found.title, author: found.author, description: found.description,
              website: found.website, checked_at: Time.current, next_check_at: CHECKED_EVERY.from_now, error: nil)
      fresh = Episode.keep!(self, found.entries)
    end

    DressPodcastJob.perform_later(tenant_id, id, found.art) if found.art.present? && found.art != art_source
    save_new!(fresh) unless first
    self
  end

  def dress!(source)
    got = Download.of(source, max_bytes: ART_BYTES)
    update!(art: drawn(got.bytes), art_source: source, art_at: Time.current)
  end

  def art_url
    "/podcasts/#{id}/cover?v=#{art_at.to_i}" if art_at
  end

  private

    def save_new!(guids)
      return unless following? && guids.any? && Resource.stores.exists?

      episodes.where(guid_digest: guids, published_at: [ nil, (followed_at - 1.day).. ])
              .newest_first.limit(SAVED_PER_CHECK).each(&:save_audio!)
    end

    def drawn(bytes)
      require "vips"
      Vips.block_untrusted(true)

      header = Vips::Image.new_from_buffer(bytes, "")
      raise Download::Failed, "the cover is too large" if header.width * header.height > ART_PIXELS

      image = Vips::Image.thumbnail_buffer(bytes, ART_EDGE, size: :down, export_profile: "srgb")
      image = image.flatten(background: Sight::WHITE) if image.has_alpha?
      image.jpegsave_buffer(Q: 85, **Sight.stripped)
    rescue Vips::Error
      raise Download::Failed, "the cover is not a picture xixo can read"
    end
end
