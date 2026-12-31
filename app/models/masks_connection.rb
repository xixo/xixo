class MasksConnection < ApplicationRecord
  encrypts :client_secret
  encrypts :registration_access_token

  def self.held
    order(:id).first || create!
  end
end
