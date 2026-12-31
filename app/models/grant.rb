class Grant
  class Denied < StandardError; end

  DESCRIBED = {
    "xixo:catalog:read" => "Read your catalog",
    "xixo:catalog:write" => "Change your catalog",
    "xixo:web:read" => "Search the web",
    "xixo:web:keep" => "Keep pages from the web",
    "xixo:mcp:call" => "Use the servers you have added",
    "xixo:resources:read" => "Read your places",
    "xixo:resources:command" => "Act on your places",
    "xixo:settings:read" => "Read your settings",
    "xixo:settings:write" => "Change your settings",
    "xixo:settings:admin" => "Change what everyone shares: settings and places"
  }.freeze

  NAMESPACE = "xixo:".freeze

  MACHINE = "xixo:link".freeze

  SCOPES = DESCRIBED.keys.freeze

  ADMINISTRATIVE = %w[xixo:settings:admin].freeze

  OWNER = "owner".freeze

  OFFERED = DESCRIBED

  SIGN_IN = (SCOPES - ADMINISTRATIVE).freeze

  CROSSING = {
    catalog: "this run has read the web, so it can no longer read the catalog or a place's files. " \
             "Answer from what you have already read",
    web: "this run has read the catalog, so it can no longer reach the web or send anything to a machine. " \
         "Answer from what you have already read"
  }.freeze

  attr_reader :tenant, :claims

  def initialize(tenant:, claims:, agent: false, speaking_for: nil)
    @tenant = tenant
    @claims = claims
    @agent = agent
    @speaking_for = speaking_for

    verify_tenant!
    verify_member!
  end

  def subject
    claims.subject
  end

  def agent?
    @agent
  end

  def speaks_for
    agent? ? @speaking_for : subject
  end

  def scopes
    @scopes ||= claims.scopes & SCOPES
  end

  def expires_at
    claims.expires_at
  end

  def permits?(scope)
    scopes.include?(scope.to_s)
  end

  ADMINISTERING = "Sign in as an administrator on the Resources page, or connect again and approve the " \
                  "administrator scope, then try again".freeze

  def administers?
    ADMINISTRATIVE.all? { |scope| permits?(scope) } && (!member_only? || claims.organization.role?(OWNER))
  end

  def administer!(what)
    raise Denied, "only an administrator #{what}. #{ADMINISTERING}" unless administers?

    true
  end

  def permit!(scope)
    raise Denied, "this token does not carry #{scope}" unless permits?(scope)

    true
  end

  def read_privately!(feeds)
    @privately = true if Array(feeds).any? { |feed| feed.readers.present? }
  end

  def privately?
    @privately == true
  end

  def keep_to_reader!(feed)
    return unless privately? && speaks_for.present?

    feed.update_columns(readers: [ speaks_for ])
    SearchIndex.index(feed)
  end

  def reaches!(side)
    return true unless agent?

    @reached ||= Set.new
    raise Denied, CROSSING.fetch(side) if (@reached - [ side ]).any?

    @reached << side
    true
  end

  def tools
    (Tool.all + proxied).select { |tool| permits?(tool.scope) }
                        .map { |tool| tool.respond_to?(:for) ? tool.for(self) : tool }
  end

  def proxied
    return [] unless permits?(Resource::Mcp::SCOPE)

    Resource.capable_of(:tools).reachable_by(self).flat_map(&:proxied_tools)
  end

  private

    def verify_tenant!
      claimed = claims.tenant.subdomain
      return if claimed.blank?

      expected = issuing_tenant
      return if claimed == expected

      raise Denied, "this token was issued for #{claimed}, not #{expected}"
    end

    def member_only?
      Tenant.shared? && claims.issuer.present? && !Resource::Machine::Caller.machine?(claims)
    end

    def verify_member!
      return unless member_only?
      return if claims.organization.key == tenant.subdomain

      raise Denied, "this sign-in is not for #{tenant.subdomain}. Sign in again and choose #{tenant.subdomain}"
    end

    def issuing_tenant
      return tenant.subdomain if claims.issuer.blank?

      Masks::Client::Issuer.resolve(claims.issuer).tenant.to_h["subdomain"].presence ||
        raise(Denied, "#{claims.issuer} does not say which tenant it is")
    rescue Masks::Client::Error => e
      raise Denied, "#{claims.issuer} could not be asked which tenant it is: #{e.message}"
    end
end
