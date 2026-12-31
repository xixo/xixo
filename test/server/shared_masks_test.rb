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

  test "the connection is asked for once, with a pattern that covers every tenant's address" do
    skip "needs a masks client that asks for one connection for every organization" unless Masks::Rails.config.respond_to?(:organization_addresses=)

    post "/auth/handshake", headers: { "HTTP_HOST" => "demo.xixo.test" }

    assert_response :redirect

    query = Rack::Utils.parse_query(URI.parse(response.location).query)

    assert response.location.start_with?("#{issuer.url_for(POOL)}/handshake")
    assert_equal "http://{organization}.xixo.test/mcp", query["resource"]
    assert_equal [ "http://{organization}.xixo.test/auth/callback", "http://{organization}.xixo.test/connect/callback" ],
                 query["redirect_uris"]
    assert_equal "http://demo.xixo.test/auth/handshake/callback", query["return_to"]
  end

  test "every tenant uses the one connection, and it is kept apart from any tenant's row" do
    registration = Struct.new(:client_id, :client_secret, :access_token, :uri)
      .new("the-service", "kept-once", "registration-token", "#{issuer.url_for(POOL)}/register/the-service")

    @demo.connect!(registration)

    assert @acme.reload.connected?
    assert_equal "the-service", @acme.masks_credentials[:client_id]
    assert_equal @demo.masks_credentials, @acme.masks_credentials
    assert_nil @demo.reload.client_id
    assert_nil @acme.client_id
    assert_equal 1, MasksConnection.count
    assert_no_match(/kept-once/, MasksConnection.connection.select_value("SELECT client_secret FROM masks_connections"))
  end

  test "no tenant's administrator can disconnect the service" do
    owner = Struct.new(:organization) do
      def privilege?(*) = true
      def role?(*) = true
    end.new(Struct.new(:key).new("demo"))

    request = Struct.new(:host).new("demo.xixo.test")

    assert_not Tenant.manages?(request, owner)

    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template

    assert Tenant.manages?(request, owner)
  end

  test "a tenant behind its own masks keeps its connection on its own row" do
    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template
    connect!(@demo)

    assert @demo.connected?
    assert_not @acme.reload.connected?
    assert_equal 0, MasksConnection.count
  end

  private

    def ask(
tenant, member_of:, audience: tenant, role: "member")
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
