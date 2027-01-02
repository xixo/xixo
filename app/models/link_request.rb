class LinkRequest < ApplicationRecord
  include TenantScoped

  STATUSES = %w[pending approved handed linked denied].freeze
  LASTS = 10.minutes
  POLLED_EVERY = 5
  ALPHABET = "BCDFGHJKLMNPQRSTVWXZ".chars.freeze
  CODE_LENGTH = 8
  CODE = /\A[#{ALPHABET.join}]{4}-?[#{ALPHABET.join}]{4}\z/
  MOST_PENDING = 20
  MOST_PENDING_FROM = 3
  MOST_HOSTNAME = 63
  MEMBER_LINES = %w[catalog].freeze

  class Refused < StandardError; end

  Started = Data.define(:request, :device_code)
  Added = Data.define(:request, :device_code, :enrollment_token)

  encrypts :enrollment_token

  belongs_to :resource, class_name: "Resource::Machine", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :hostname, :user_code, :device_digest, :expires_at, presence: true

  scope :live, -> { where(expires_at: Time.current..) }
  scope :expired, -> { where(expires_at: ...Time.current) }
  scope :pending, -> { live.where(status: "pending") }
  scope :shown, -> { live.where(status: %w[pending approved handed linked]).order(:created_at) }

  class << self
    def start!(said, remote_ip:)
      expired.delete_all
      raise Refused, "xixo is waiting on too many machines to link up. Try again in a few minutes" if pending.count >= MOST_PENDING
      raise Refused, "this address is already waiting on #{MOST_PENDING_FROM} machines to link up" if pending.where(remote_ip: remote_ip).count >= MOST_PENDING_FROM

      device_code = SecureRandom.urlsafe_base64(32)
      request = create!(said(said).merge(device_digest: digest(device_code), user_code: fresh_code, remote_ip: remote_ip,
                                         expires_at: LASTS.from_now))
      request.announce!

      Started.new(request: request, device_code: device_code)
    end

    def added!(said, grant:, remote_ip:, minter: Resource::Machine::Enrollment.method(:mint))
      grant.administer!("adds a machine")
      expired.delete_all
      unwanted = Array(said.to_h["off"]).map(&:to_s)
      unknown = unwanted - Resource::Machine::Plan::KEYS
      raise Refused, "the plan has no line #{unknown.to_sentence}" if unknown.any?

      device_code = SecureRandom.urlsafe_base64(32)
      attributes = said(said)
      token = minter.call(Current.tenant, name: attributes[:hostname])
      request = create!(attributes.merge(
        device_digest: digest(device_code), user_code: fresh_code, remote_ip: remote_ip, expires_at: LASTS.from_now,
        status: "handed", decided_by: grant.speaks_for, decided_at: Time.current, polled_at: Time.current,
        details: attributes[:details].merge("off" => unwanted.uniq), resource: relinked(said.to_h["key"])
      ))
      request.announce!

      Added.new(request: request, device_code: device_code, enrollment_token: token)
    end

    def presented(device_code)
      return nil if device_code.blank? || device_code.to_s.bytesize > 128

      find_by(device_digest: digest(device_code))
    end

    def by_code(code)
      held = normalized(code)
      held && live.find_by(user_code: held)
    end

    def normalized(code)
      held = code.to_s.upcase.delete("-").strip
      return nil unless held.match?(CODE)

      "#{held[0, 4]}-#{held[4, 4]}"
    end

    def digest(code)
      Digest::SHA256.hexdigest(code.to_s)
    end

    private

      def said(said)
        said = said.to_h
        folders = Resource::Machine::Hello.folders(said["folders"])

        {
          hostname: hostname(said["hostname"]),
          os: Resource::Machine::Hello.text(said["os"])&.first(32),
          arch: Resource::Machine::Hello.text(said["arch"])&.first(32),
          folders: folders,
          writable: Resource::Machine::Hello.folders(said["writable"]) & folders,
          details: Resource::Machine::Description.from(said["details"], folders)
        }
      end

      def relinked(key)
        return nil if key.blank?

        held = Resource::Machine.active.find_by(key: key.to_s) || raise(Refused, "no machine is linked as #{key}")
        raise Refused, "#{key} belongs to the person who linked it up, so only they link it up again" if held.own?

        held
      end

      def hostname(given)
        named = Resource::Machine::Hello.text(given).to_s.downcase.gsub(/[^a-z0-9.-]+/, "-").first(MOST_HOSTNAME)
        named = named.delete_prefix("-").delete_suffix("-")
        raise Refused, "the machine named no hostname" if named.blank?

        named
      end

      def fresh_code
        loop do
          drawn = Array.new(CODE_LENGTH) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join
          code = "#{drawn[0, 4]}-#{drawn[4, 4]}"
          return code unless exists?(user_code: code)
        end
      end
  end

  def live?
    expires_at > Time.current
  end

  def pending?
    status == "pending" && live?
  end

  def plan
    Resource::Machine::Plan.lines(details, folders: folders, writable: writable, off: off)
  end

  def off
    Array(details.to_h["off"]).grep(String) & Resource::Machine::Plan::KEYS
  end

  def approve!(grant, off: [], code: nil, minter: Resource::Machine::Enrollment.method(:mint))
    unwanted = Array(off).map(&:to_s)
    unknown = unwanted - Resource::Machine::Plan::KEYS
    raise Refused, "the plan has no line #{unknown.to_sentence}" if unknown.any?

    unless grant.administers?
      raise Grant::Denied, "only a signed-in person links up a machine" if grant.speaks_for.blank?
      raise Refused, "give the code the machine shows" unless shown_as?(code)

      unwanted |= Resource::Machine::Plan::KEYS - MEMBER_LINES
      own = true
    end

    with_lock do
      raise Refused, "that request is no longer waiting" unless pending?

      token = minter.call(tenant, name: hostname)
      update!(status: "approved", enrollment_token: token, decided_by: grant.speaks_for, decided_at: Time.current,
              expires_at: LASTS.from_now, details: details.to_h.merge({ "off" => unwanted.uniq, "own" => own }.compact))
    end
    announce!
  end

  def own?
    details.to_h["own"] == true
  end

  def shown_as?(code)
    held = self.class.normalized(code)
    held.present? && ActiveSupport::SecurityUtils.secure_compare(held, user_code)
  end

  def deny!(grant, code: nil)
    grant.administer!("denies a machine") unless grant.speaks_for.present? && shown_as?(code)

    with_lock do
      raise Refused, "that request is no longer waiting" unless pending?

      update!(status: "denied", decided_by: grant.speaks_for, decided_at: Time.current)
    end
    announce!
  end

  def polled!
    with_lock do
      next :expired_token unless live?
      next :access_denied if status == "denied"
      next :slow_down if polled_at && polled_at > (POLLED_EVERY - 1).seconds.ago

      update!(polled_at: Time.current)
      next :authorization_pending if status == "pending"
      next :expired_token unless status == "approved" && enrollment_token.present?

      token = enrollment_token
      update!(status: "handed", enrollment_token: nil)
      token
    end
  end

  def link!(client_id)
    raise Refused, "that is not a client id xixo link prints" unless client_id.to_s.match?(Resource::Machine::CLIENT_ID)

    machine = with_lock do
      raise Refused, "that request is not one xixo is waiting on. Run the command again" unless status == "handed" && live?
      raise Refused, "another machine is linked as that client already" if Resource::Machine.enrolled(client_id)

      made = relinking? ? resource.relinked!(self, client_id) : Resource::Machine.approved!(self, client_id)
      update!(status: "linked", resource: made)
      made
    end
    announce!
    machine
  end

  def relinking?
    resource.present? && resource.archived_at.nil?
  end

  def announce!
    XixoSchema.subscriptions.trigger(:link_request_changed, {}, self, scope: tenant_id)
  rescue StandardError => e
    Rails.logger.warn "link request #{id} could not announce: #{e.message}"
    Rails.error.report(e, handled: true)
  end
end
