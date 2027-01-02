class FoundingInvite < ApplicationRecord
  ALPHABET = "ABCDEFGHJKMNPQRSTVWXYZ23456789".chars.freeze
  GROUPS = 3
  LENGTH = 4

  class Refused < StandardError; end

  scope :open, -> { where(redeemed_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  def self.issue!(note: nil, expires_in: nil)
    code = Array.new(GROUPS) { Array.new(LENGTH) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join }.join("-")
    create!(digest: digest_of(code), note: note.presence, expires_at: expires_in && Time.current + expires_in)

    code
  end

  def self.open?(code)
    open.exists?(digest: digest_of(code))
  end

  def self.redeem!(code, by:, subdomain:)
    held = open.lock.find_by(digest: digest_of(code))

    raise Refused, "invalid-code" if held.nil?

    held.update!(redeemed_at: Time.current, redeemed_by: by, subdomain: subdomain)
    held
  end

  def self.digest_of(code)
    Digest::SHA256.hexdigest(code.to_s.upcase.gsub(/[^A-Z0-9]/, ""))
  end
end
