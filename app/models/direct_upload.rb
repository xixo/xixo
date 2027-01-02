class DirectUpload < ApplicationRecord
  include TenantScoped

  LIFETIME = 12.hours
  LONGEST = 7.days

  belongs_to :resource

  has_secure_token :token

  scope :waiting, -> { where(expires_at: Time.current..) }
  scope :lapsed, -> { where(expires_at: ...Time.current) }

  validates :path, :locator_key, :mime, presence: true
  validates :size, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :digest, format: { with: /\A\h{64}\z/ }, allow_nil: true

  before_validation(on: :create) { self.expires_at ||= LIFETIME.from_now }

  def self.open_to(grant, token)
    waiting.find_by(token: token.to_s, subject: grant&.subject)
  end

  def sliced?
    part_size.present?
  end

  def parts
    sliced? ? [ (size + part_size - 1) / part_size, 1 ].max : 0
  end

  def length_of(number)
    number == parts ? size - part_size * (parts - 1) : part_size
  end

  def begin!
    update!(upload_id: resource.start_parts(locator_key, mime: mime))
  rescue Resource::Failed, Resource::Refused, PublicFetch::Blocked
    destroy!
    raise
  end

  def offer
    sliced? ? { "parts" => { "count" => parts, "size" => part_size } } : ticket
  end

  def ticket
    resource.ticket(locator_key, size: size, mime: mime, digest: digest, expires_in: remaining)
  end

  def part(number)
    asked = Integer(number.to_s, 10, exception: false)

    raise Resource::Refused, "#{path} has no part #{number}" unless sliced? && upload_id && asked&.between?(1, parts)

    still_sending!
    resource.part_ticket(locator_key, upload_id: upload_id, number: asked, size: length_of(asked), expires_in: remaining)
  end

  def give_up!
    lapse! if sliced?
  end

  def lapse!
    resource.abandon(locator_key, upload_id) if upload_id
    resource.discard(locator_key) unless Reference.exists?(resource: resource, locator_key: locator_key)
    destroy!
  rescue Resource::Failed, PublicFetch::Blocked
    nil
  end

  private

    def still_sending!
      wanted = [ LIFETIME.from_now, created_at + LONGEST ].min
      return if wanted < expires_at + 1.hour

      update_columns(expires_at: wanted)
    end

    def remaining
      [ (expires_at - Time.current).to_i, 60 ].max
    end
end
