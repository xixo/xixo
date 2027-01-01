# frozen_string_literal: true

module Types
  class TenantType < Types::BaseObject
    field :id, ID, null: false
    field :subdomain, String, null: false
    field :name, String, null: false
    field :front_door_url, String, null: true,
                                   description: "The address that lists every xixo the person can open. It is null unless one masks serves many xixos."

    def front_door_url
      Tenant.front_door&.then { |origin| "#{origin}/?all=1" }
    end
  end
end
