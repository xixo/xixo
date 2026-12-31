class FrontDoor
  JOINED = "orgs".freeze
  INVITED = "org_invitations".freeze

  Place = Data.define(:key, :name, :role, :url)

  def initialize(visit)
    @visit = visit
  end

  def tenants
    @tenants ||= begin
      joined = held(JOINED)
      served = Tenant.where(subdomain: joined.map { |organization| organization["key"].to_s }).index_by(&:subdomain)

      joined.filter_map do |organization|
        tenant = served[organization["key"].to_s]

        next if tenant.nil?

        Place.new(key: tenant.subdomain, name: organization["name"].presence || tenant.name, role: organization["role"],
                  url: "#{tenant.origin}#{Masks::Rails::Engine.routes.url_helpers.start_path}")
      end
    end
  end

  def invitations
    @invitations ||= held(INVITED).map do |organization|
      Place.new(key: organization["key"].to_s, name: organization["name"].presence || organization["key"].to_s,
                role: organization["role"], url: @visit.account_url)
    end
  end

  private

    def held(claim)
      Array(current[claim]).select { |entry| entry.is_a?(Hash) }
    end

    def current
      @current ||= @visit.session.userinfo(@visit.tokens).to_h
    rescue Masks::Client::Error
      @current = @visit.masked.to_h.then do |seen|
        { JOINED => seen["organizations"], INVITED => seen["invitations"] }
      end
    end
end
