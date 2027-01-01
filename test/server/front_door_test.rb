require "test_helper"

class FrontDoorTest < ActionDispatch::IntegrationTest
  POOL = "pool".freeze
  FRONT = { "HTTP_HOST" => "xixo.test" }.freeze

  setup do
    ENV["MASKS_ISSUER_TEMPLATE"] = issuer.url_for(POOL)
    ENV["XIXO_PUBLIC_ORIGIN"] = "http://%{subdomain}.xixo.test"

    @demo = Tenant.create!(subdomain: "demo", name: "Demo")
    @acme = Tenant.create!(subdomain: "acme", name: "Acme")
  end

  teardown do
    ENV["XIXO_PUBLIC_ORIGIN"] = nil
    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template
    issuer.userinfo = nil
  end

  test "the front door is the address above every tenant, and only when one masks serves them all" do
    assert_equal "http://xixo.test", Tenant.front_door
    assert Tenant.front_door?("xixo.test")
    assert_not Tenant.front_door?("demo.xixo.test")
    assert_not Tenant.front_door?("evil.test")

    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template

    assert_nil Tenant.front_door
    assert_not Tenant.front_door?("xixo.test")
  end

test "a tenant names the list of every xixo a person can open, and only when one masks serves them all" do
    asked = lambda do
      claims = { "sub" => "ada", "scope" => Grant::SCOPES.join(" "), "org" => { "key" => "demo", "role" => "member" } }
      grant = Grant.new(tenant: @demo, claims: Masks::Client::Claims.new(claims))
      XixoSchema.execute("{ tenant { name frontDoorUrl } }", context: { tenant: @demo, tenant_id: @demo.id, grant: grant }).to_h.dig("data", "tenant")
    end

    assert_equal({ "name" => "Demo", "frontDoorUrl" => "http://xixo.test/?all=1" }, asked.call)

    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template

    assert_nil asked.call["frontDoorUrl"]
  end

  test "an unconnected front door asks masks for one connection that covers every tenant and itself" do
    get "/", headers: FRONT

    assert_redirected_to "/auth/handshake"

    post "/auth/handshake", headers: FRONT
    query = Rack::Utils.parse_query(URI.parse(response.location).query)

    assert_equal "http://{organization}.xixo.test/mcp", query["resource"]
    assert_includes query["redirect_uris"], "http://{organization}.xixo.test/auth/callback"
    assert_includes query["redirect_uris"], "http://xixo.test/auth/callback"
    assert_equal "http://xixo.test/auth/handshake/callback", query["return_to"]
    assert_includes query["scope"].split, "memberships"
  end

  test "a visitor is offered Sign in, and the sign-in names no tenant" do
    connected!

    get "/", headers: FRONT

    assert_response :success
    assert_match "Sign in", response.body

    get "/auth", headers: FRONT
    query = Rack::Utils.parse_query(URI.parse(response.location).query)

    assert_equal "openid profile email memberships", query["scope"]
    assert_nil query["organization"]
    assert_nil query["resource"]
    assert_equal "http://xixo.test/auth/callback", query["redirect_uri"]
  end

  test "the front door serves nothing of a tenant" do
    connected!

    [ "/settings", "/mcp", "/link.sh", "/jobs", "/references/1/content" ].each do |path|
      get path, headers: FRONT

      assert_response :not_found, path
    end

    post "/graphql", params: { query: "{ tenant { subdomain } }" }, headers: FRONT

    assert_response :not_found
  end

  test "a signed-in person sees the tenants they belong to and the ones they are invited to" do
    connected!
    issuer.userinfo = {
      "sub" => "test", "name" => "Ada",
      "orgs" => [ { "id" => "1", "key" => "acme", "name" => "Acme Corp", "role" => "owner" },
                  { "id" => "2", "key" => "demo", "name" => "Demo", "role" => "member" },
                  { "id" => "3", "key" => "unserved", "name" => "No tenant here", "role" => "member" } ],
      "org_invitations" => [ { "id" => "4", "key" => "globex", "name" => "Globex", "role" => "member" } ]
    }
    sign_in_at_the_front_door

    get "/", headers: FRONT

    assert_response :success
    assert_select "a.place[href='http://acme.xixo.test/auth/']", /Acme Corp/
    assert_select "a.place[href='http://demo.xixo.test/auth/']", /Demo/
    assert_select "a.place", text: /Globex/
    assert_no_match(/No tenant here/, response.body)
    assert_no_match(/globex\.xixo\.test/, response.body)
  end

  test "a person with one tenant goes straight to it" do
    connected!
    issuer.userinfo = { "sub" => "test", "orgs" => [ { "id" => "1", "key" => "acme", "name" => "Acme", "role" => "owner" } ] }
    sign_in_at_the_front_door

    get "/", headers: FRONT

    assert_redirected_to "http://acme.xixo.test/auth/"

    get "/?all=1", headers: FRONT

    assert_response :success
  end

  test "a person with no tenant is told so" do
    connected!
    issuer.userinfo = { "sub" => "test", "orgs" => [], "org_invitations" => [] }
    sign_in_at_the_front_door

    get "/", headers: FRONT

    assert_response :success
    assert_match "You have no xixo here yet", response.body
  end

  test "a person whose token masks refuses is signed out, and sees no list" do
    connected!
    issuer.userinfo = { "sub" => "test", "orgs" => [ { "id" => "1", "key" => "acme", "name" => "Acme Corp", "role" => "owner" },
                                                     { "id" => "2", "key" => "demo", "name" => "Demo", "role" => "member" } ] }
    sign_in_at_the_front_door
    issuer.userinfo = { "error" => "invalid_token" }

    get "/", headers: FRONT

    assert_response :success
    assert_match "Sign in", response.body
    assert_no_match(/Acme Corp/, response.body)

    issuer.userinfo = { "sub" => "test", "orgs" => [ { "id" => "1", "key" => "acme", "name" => "Acme Corp", "role" => "owner" } ] }
    get "/", headers: FRONT

    assert_match "Sign in", response.body
    assert_no_match(/Acme Corp/, response.body)
  end

  test "the session cookie at the front door holds no list of organizations" do
    connected!
    issuer.userinfo = { "sub" => "test", "orgs" => Array.new(60) { |n| { "id" => n.to_s, "key" => "tenant-#{n}", "name" => "Tenant number #{n}", "role" => "member" } } }
    sign_in_at_the_front_door

    get "/", headers: FRONT

    assert_response :success
    assert_operator cookies.to_hash.values.sum(&:bytesize), :<, 4096
  end

  test "the front door says where masks is and where each tenant answers" do
    get "/.well-known/xixo", headers: FRONT

    assert_response :success
    assert_equal({ "issuer" => issuer.url_for(POOL), "tenant_origin" => "http://{tenant}.xixo.test", "resource" => "http://xixo.test/mcp",
                   "scopes_supported" => Grant::SCOPES, "founding" => "off" }, response.parsed_body)

    get "/.well-known/xixo", headers: { "HTTP_HOST" => "demo.xixo.test" }

    assert_not_equal "application/json", response.media_type
  end

  test "the front door describes its scopes, so a sign-in there reads in plain words" do
    get "/.well-known/oauth-protected-resource/mcp", headers: FRONT

    assert_response :success
    assert_equal "http://xixo.test/mcp", response.parsed_body["resource"]
    assert_equal [ issuer.url_for(POOL) ], response.parsed_body["authorization_servers"]
    assert_equal Grant::OFFERED, response.parsed_body["scope_descriptions"]
  end

  test "a machine is enrolled for its own tenant's address" do
    connected!

    Tenant.switch(@acme) { Resource::Machine::Enrollment.mint(@acme, name: "nas") }

    assert_equal "http://acme.xixo.test/mcp", issuer.enrollments.last["resource"]
  end

  private

    def connected!
      MasksConnection.held.update!(client_id: "the-service", client_secret: "kept-once", connected_at: Time.current)
    end

    def sign_in_at_the_front_door
      get "/auth", headers: FRONT
      granted = issuer.authorize!(response.location, scopes: %w[openid profile email memberships])
      get "/auth/callback", params: { code: granted[:code], state: granted[:state] }, headers: FRONT

      assert_response :redirect
    end
end
