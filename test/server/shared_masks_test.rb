require "test_helper"

class SharedMasksTest < ActionDispatch::IntegrationTest
  POOL = "pool".freeze
  CATALOG = "{ tenant { subdomain } feeds { nodes { title } } }".freeze

  setup do
    ENV["MASKS_ISSUER_TEMPLATE"] = issuer.url_for(POOL)

    @demo = Tenant.create!(subdomain: "demo", name: "Demo")
    @acme = Tenant.create!(subdomain: "acme", name: "Acme")

    Tenant.switch(@demo) { Feed.create!(type: Feed::FILE, key: "Demo invoice", title: "Demo invoice") }
    Tenant.switch(@acme) { Feed.create!(type: Feed::FILE, key: "Acme's invoice", title: "Acme's invoice") }
  end

  test "a member of a tenant's organization reads that tenant's catalog" do
    ask(@demo, member_of: "demo")

    assert_response :success
    assert_equal [ "Demo invoice" ], response.parsed_body.dig("data", "feeds", "nodes").map { |feed| feed["title"] }
  end

  test "somebody in the pool who is not a member of the tenant is refused, with a token made out to it" do
    ask(@acme, member_of: "demo")

    assert_refused
  end

  test "somebody in the pool with no organization at all is refused" do
    ask(@acme, member_of: nil)

    assert_refused
  end

  test "a member's token made out to one tenant opens nothing at another" do
    ask(@acme, member_of: "acme", audience: @demo)

    assert_refused
  end

  private

    def ask(tenant, member_of:, audience: tenant, role: "member")
      token = issuer.mint(
        subdomain: POOL, scopes: Grant::SIGN_IN, audience: "http://#{audience.subdomain}.xixo.test/mcp",
        org: member_of && { "id" => SecureRandom.uuid, "key" => member_of, "name" => member_of, "role" => role }
      )

      host! "#{tenant.subdomain}.xixo.test"
      post "/graphql", params: { query: CATALOG }, headers: { "Authorization" => "Bearer #{token}" }
    end

    def assert_refused
      assert_includes [ 401, 403 ], response.status
      assert_no_match(/invoice/, response.body)
    end
end
