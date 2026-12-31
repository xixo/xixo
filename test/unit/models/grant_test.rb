require "test_helper"

class GrantTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "grant-#{SecureRandom.hex(4)}", name: "Grants")
  end

  test "the granted scopes are the intersection with the ones this app defines" do
    grant = build(scope: "openid xixo:catalog:read profile xixo:resources:command nonsense")

    assert_equal [ "xixo:catalog:read", "xixo:resources:command" ], grant.scopes
  end

  test "the tool list is the grant, so an ungranted tool is never registered" do
    names = build(scope: "xixo:catalog:read").tools.map(&:tool_name)

    assert_equal %w[search feed todos], names
    assert_empty build(scope: "openid").tools
  end

  test "a token whose tenant claim names another tenant is refused" do
    error = assert_raises(Grant::Denied) do
      build(scope: "xixo:catalog:read", tenant: { "subdomain" => "somebody-else" })
    end

    assert_match(/issued for somebody-else/, error.message)
  end

  test "a token with a matching tenant claim is accepted" do
    grant = build(scope: "xixo:catalog:read", tenant: { "subdomain" => @tenant.subdomain })

    assert grant.permits?("xixo:catalog:read")
  end

  test "a token carrying no tenant claim is accepted, since the audience already bound it" do
    assert build(scope: "xixo:catalog:read").permits?("xixo:catalog:read")
  end

  test "one fixed issuer names its own tenant, which need not share this tenant's subdomain" do
    issuer = FakeIssuer.current.url_for("masks")

    grant = build(scope: "xixo:catalog:read", tenant: { "subdomain" => "masks" }, issuer: issuer)

    assert grant.permits?("xixo:catalog:read")
  end

  test "a token claiming a tenant other than the one its issuer speaks for is refused" do
    issuer = FakeIssuer.current.url_for("masks")

    error = assert_raises(Grant::Denied) do
      build(scope: "xixo:catalog:read", tenant: { "subdomain" => "acme" }, issuer: issuer)
    end

    assert_match(/issued for acme, not masks/, error.message)
  end

  test "on one shared masks, a token that names no organization is refused" do
    shared do |issuer|
      error = assert_raises(Grant::Denied) { build(scope: "xixo:catalog:read", issuer: issuer) }

      assert_match(/is not for #{@tenant.subdomain}/, error.message)
    end
  end

  test "on one shared masks, a member of another tenant's organization is refused" do
    shared do |issuer|
      assert_raises(Grant::Denied) do
        build(scope: "xixo:catalog:read", issuer: issuer, org: { "key" => "somebody-else", "role" => "owner" })
      end
    end
  end

  test "on one shared masks, a member of this tenant's organization is let in" do
    shared do |issuer|
      grant = build(scope: "xixo:catalog:read", issuer: issuer, org: { "key" => @tenant.subdomain, "role" => "member" })

      assert grant.permits?("xixo:catalog:read")
    end
  end

  test "on one shared masks, the administrator scope administers only in an owner's hands" do
    shared do |issuer|
      scope = "xixo:catalog:read xixo:settings:admin"
      member = build(scope: scope, issuer: issuer, org: { "key" => @tenant.subdomain, "role" => "member" })
      owner = build(scope: scope, issuer: issuer, org: { "key" => @tenant.subdomain, "role" => "owner" })

      assert_not member.administers?
      assert owner.administers?
    end
  end

  test "on one shared masks, a grant xixo makes for its own agent needs no organization" do
    shared do
      feed = Tenant.switch(@tenant) { Feed.create!(type: Feed::FILE, key: "an agent", title: "An agent") }

      assert Tenant.switch(@tenant) { feed.grant }.permits?("xixo:catalog:read")
    end
  end

  test "one tenant behind one fixed issuer is not a shared masks, and asks for no organization" do
    shared do |issuer|
      held = Rails.configuration.xixo.tenant
      Rails.configuration.xixo.tenant = @tenant.subdomain

      assert_not Tenant.shared?
      assert build(scope: "xixo:settings:admin", issuer: issuer).administers?
    ensure
      Rails.configuration.xixo.tenant = held
    end
  end

  private

    def shared
      held = ENV["MASKS_ISSUER_TEMPLATE"]
      ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.current.url_for("masks")

      yield ENV["MASKS_ISSUER_TEMPLATE"]
    ensure
      ENV["MASKS_ISSUER_TEMPLATE"] = held
    end

    def build(scope:, tenant: nil, issuer: nil, org: nil)
      claims = { "sub" => "someone", "scope" => scope, "exp" => 1.hour.from_now.to_i }
      claims["tenant"] = tenant if tenant
      claims["iss"] = issuer if issuer
      claims["org"] = org if org

      Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new(claims))
    end
end
