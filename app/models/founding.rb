class Founding
  OFF = "off".freeze
  INVITE = "invite".freeze
  OPEN = "open".freeze
  MODES = [ OFF, INVITE, OPEN ].freeze
  SCOPE = "masks:organizations".freeze

  class Refused < StandardError
    attr_reader :field

    def initialize(reason, field)
      @field = field

      super(reason)
    end
  end

  MESSAGES = {
    "closed" => "This service does not take new xixos.",
    "missing-name" => "Pick a name.",
    "invalid-name" => "A name is 3 to 32 lower case letters, digits, and hyphens, and starts with a letter.",
    "reserved-name" => "That name is reserved. Pick another.",
    "taken-name" => "That name is taken. Pick another.",
    "invalid-code" => "That invite code is not valid.",
    "unavailable" => "The xixo was not created. Try again in a minute."
  }.freeze

  NAME = /\A[a-z][a-z0-9-]{1,30}[a-z0-9]\z/

  def self.mode
    held = ENV["XIXO_FOUNDING"].to_s.strip.downcase

    Tenant.front_door.present? && MODES.include?(held) && Masks::Client::Session.method_defined?(:found_organization) ? held : OFF
  end

  def self.on?
    mode != OFF
  end

  def self.told(refusal)
    MESSAGES.fetch(refusal.message, MESSAGES["unavailable"])
  end

  attr_reader :key, :name, :tenant

  def initialize(owner:, key:, code:, session:, name: nil)
    @owner = owner.to_s
    @key = key.to_s.strip.downcase
    @name = name.to_s.strip.presence || @key.capitalize
    @code = code
    @session = session
  end

  def check!
    refuse!("closed", nil) unless self.class.on?
    named!
    refuse!("invalid-code", "code") if self.class.mode == INVITE && !FoundingInvite.open?(@code)

    self
  end

  def create!
    refuse!("closed", nil) unless self.class.on? && @owner.present?
    named!

    invite = nil

    FoundingInvite.transaction do
      invite = FoundingInvite.redeem!(@code, by: @owner, subdomain: key) if self.class.mode == INVITE
      @session.found_organization(key: key, name: name, owner: @owner)
    end

    @tenant = settle(invite)

    self
  rescue FoundingInvite::Refused
    refuse!("invalid-code", "code")
  rescue Masks::Client::Refused => refused
    refuse!(refused.refused?("taken-key") ? "taken-name" : "unavailable", "name")
  rescue Masks::Client::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    refuse!("unavailable", nil)
  end

  private

    def named!
      refuse!("missing-name", "name") if key.empty?
      refuse!("invalid-name", "name") unless key.match?(NAME)
      refuse!("reserved-name", "name") if Tenant.reserved.include?(key)
      refuse!("taken-name", "name") if Tenant.exists?(subdomain: key)
    end

    def settle(invite)
      Tenant.found!(key, name: name)
    rescue StandardError => e
      invite&.update!(redeemed_at: nil, redeemed_by: nil, subdomain: nil)
      Rails.logger.error("founding: masks holds #{key} and xixo did not create it: #{e.class}: #{e.message}")

      refuse!("unavailable", nil)
    end

    def refuse!(reason, field)
      raise Refused.new(reason, field)
    end
end
