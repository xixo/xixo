class DirectUpload < ApplicationRecord
  include TenantScoped

  LIFETIME = 12.hours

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

  def ticket
    resource.ticket(locator_key, size: size, mime: mime, digest: digest, expires_in: [ (expires_at - Time.current).to_i, 60 ].max)
  end

  def lapse!
    resource.discard(locator_key) unless Reference.exists?(resource: resource, locator_key: locator_key)
    destroy!
  rescue Resource::Failed, PublicFetch::Blocked
    nil
  end
end
