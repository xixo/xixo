require "test_helper"

class FoundingTest < ActionDispatch::IntegrationTest
  POOL = "pool".freeze
  FRONT = { "HTTP_HOST" => "xixo.test" }.freeze

  setup do
    skip "the masks client in this bundle cannot create an organization" unless Masks::Client::Session.method_defined?(:found_organization)

    ENV["MASKS_ISSUER_TEMPLATE"] = issuer.url_for(POOL)
    ENV["XIXO_PUBLIC_ORIGIN"] = "http://%{subdomain}.xixo.test"
    ENV["XIXO_FOUNDING"] = "invite"

    MasksConnection.held.update!(client_id: "the-service", client_secret: "kept-once", connected_at: Time.current)
    issuer.userinfo = { "sub" => "test", "name" => "Ada", "orgs" => [], "org_invitations" => [] }
    issuer.founded.clear
    issuer.taken = []
  end

  teardown do
    ENV["XIXO_FOUNDING"] = nil
    ENV["XIXO_PUBLIC_ORIGIN"] = nil
    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template
    issuer.userinfo = nil
  end

  test "founding is off unless it is set, and only a front door has it" do
    assert_equal "invite", Founding.mode

    ENV["XIXO_FOUNDING"] = nil
    assert_equal "off", Founding.mode

    ENV["XIXO_FOUNDING"] = "open"
    ENV["MASKS_ISSUER_TEMPLATE"] = FakeIssuer.template
    assert_equal "off", Founding.mode
  end

  test "a signed-in person with an invite code creates a xixo, and masks is told who owns it" do
    code = FoundingInvite.issue!(note: "for ada")
    sign_in

    get "/", headers: FRONT
    assert_select "form.found input[name=name]"
    assert_select "form.found input[name=code]"

    post "/xixos", params: { name: "ada", code: code.downcase }, headers: FRONT

    assert_redirected_to "http://ada.xixo.test/auth/"
    assert Tenant.exists?(subdomain: "ada")
    assert_equal [ { "key" => "ada", "name" => "Ada", "owner" => "test", "client_id" => "the-service" } ], issuer.founded
    held = FoundingInvite.sole
    assert_equal [ "test", "ada" ], [ held.redeemed_by, held.subdomain ]
  end

  test "a link with a code fills in the form, through sign-in" do
    code = FoundingInvite.issue!

    get "/", params: { code: code }, headers: FRONT
    sign_in
    get "/", headers: FRONT

    assert_select ".invite form input[type=hidden][name=code][value=?]", code
  end

  test "a code opens one xixo only" do
    code = FoundingInvite.issue!
    sign_in
    post "/xixos", params: { name: "first", code: code }, headers: FRONT

    post "/xixos", params: { name: "second", code: code }, headers: FRONT

    assert_response :unprocessable_content
    assert_match "That invite code is not valid.", response.body
    assert_not Tenant.exists?(subdomain: "second")
  end

  test "a wrong or expired code creates nothing" do
    expired = FoundingInvite.issue!(expires_in: -1.minute)
    sign_in

    [ "AAAA-AAAA-AAAA", expired, "" ].each do |code|
      post "/xixos", params: { name: "ada", code: code }, headers: FRONT

      assert_response :unprocessable_content
    end

    assert_not Tenant.exists?(subdomain: "ada")
    assert_empty issuer.founded
  end

  test "a reserved, taken, or malformed name is refused and the code stays good" do
    Tenant.create!(subdomain: "acme", name: "Acme")
    code = FoundingInvite.issue!
    sign_in

    { "admin" => "reserved", "acme" => "taken", "A b" => "3 to 32", "" => "Pick a name" }.each do |name, told|
      post "/xixos", params: { name: name, code: code }, headers: FRONT

      assert_response :unprocessable_content
      assert_match told, response.body
    end

    assert_equal 1, FoundingInvite.open.count
  end

  test "a name masks already holds is refused, and neither the tenant nor the code is spent" do
    issuer.taken = [ "ada" ]
    code = FoundingInvite.issue!
    sign_in

    post "/xixos", params: { name: "ada", code: code }, headers: FRONT

    assert_response :unprocessable_content
    assert_match "That name is taken.", response.body
    assert_not Tenant.exists?(subdomain: "ada")
    assert_equal 1, FoundingInvite.open.count
  end

  test "a link with a code asks for a name first, then creates the xixo after sign-in" do
    code = FoundingInvite.issue!

    get "/", params: { code: code }, headers: FRONT
    assert_select "h1", "You are invited. Pick your address."
    assert_select "meta[name=referrer][content=?]", "same-origin"
    assert_select ".invite form input[name=name]"
    assert_select ".invite form input[type=hidden][name=code][value=?]", code

    post "/xixos", params: { name: "ada", code: code }, headers: FRONT
    assert_response :redirect
    assert_not Tenant.exists?(subdomain: "ada")

    sign_in
    get "/", headers: FRONT

    assert_redirected_to "http://ada.xixo.test/auth/"
    assert Tenant.exists?(subdomain: "ada")
    assert_equal "test", issuer.founded.sole["owner"]

    get "/", params: { all: 1 }, headers: FRONT
    assert_equal 1, Tenant.where(subdomain: "ada").count
  end

  test "a bad name or code is refused before sign-in" do
    Tenant.create!(subdomain: "acme", name: "Acme")
    code = FoundingInvite.issue!

    { [ "acme", code ] => "taken", [ "ada", "AAAA-AAAA-AAAA" ] => "invite code is not valid" }.each do |(name, given), told|
      post "/xixos", params: { name: name, code: given }, headers: FRONT

      assert_response :unprocessable_content
      assert_match told, response.body
    end

    assert_equal 1, FoundingInvite.open.count
  end

  test "a person with a xixo who follows a code link sees the form" do
    Tenant.create!(subdomain: "acme", name: "Acme")
    issuer.userinfo = { "sub" => "test", "name" => "Ada", "orgs" => [ { "key" => "acme", "name" => "Acme" } ], "org_invitations" => [] }
    code = FoundingInvite.issue!
    sign_in

    get "/", headers: FRONT
    assert_response :redirect

    get "/", params: { code: code }, headers: FRONT
    assert_select "h1", "You are invited. Pick your address."
    assert_select ".invite form input[type=hidden][name=code][value=?]", code
    assert_select ".invite a.place", 1
  end

  test "without a code the front door still just offers sign-in" do
    get "/", headers: FRONT

    assert_select "h1", "Everything you keep."
    assert_select "form.found", 0
  end

  test "open founding asks for no code" do
    ENV["XIXO_FOUNDING"] = "open"
    sign_in

    get "/", headers: FRONT
    assert_select "form.found input[name=code]", 0

    post "/xixos", params: { name: "ada" }, headers: FRONT

    assert_redirected_to "http://ada.xixo.test/auth/"
  end

  test "with founding off the route is not there and the page shows no form" do
    ENV["XIXO_FOUNDING"] = nil
    sign_in

    get "/", headers: FRONT
    assert_select "form.found", 0

    post "/xixos", params: { name: "ada" }, headers: FRONT

    assert_response :not_found
  end

  test "an app creates a xixo with the person's token for the front door" do
    code = FoundingInvite.issue!
    token = issuer.mint(subdomain: POOL, subject: "ada-sub", scopes: %w[openid memberships], audience: "http://xixo.test/mcp")

    post "/xixos", params: { name: "ada", code: code }, as: :json,
                   headers: FRONT.merge("Authorization" => "Bearer #{token}")

    assert_response :created
    assert_equal({ "key" => "ada", "name" => "Ada", "url" => "http://ada.xixo.test" }, response.parsed_body)
    assert_equal "ada-sub", issuer.founded.sole["owner"]
  end

  test "an app with a token for somewhere else creates nothing" do
    code = FoundingInvite.issue!
    token = issuer.mint(subdomain: POOL, subject: "ada-sub", scopes: %w[openid], audience: "http://elsewhere.test/mcp")

    post "/xixos", params: { name: "ada", code: code }, as: :json,
                   headers: FRONT.merge("Authorization" => "Bearer #{token}")

    assert_response :unauthorized
    assert_not Tenant.exists?(subdomain: "ada")
  end

  test "the service document says how a xixo is created" do
    get "/.well-known/xixo", headers: FRONT

    assert_equal [ "invite", "http://xixo.test/xixos" ], response.parsed_body.values_at("founding", "founding_endpoint")
  end

  test "the connection asks masks to let it create organizations" do
    MasksConnection.held.update!(client_id: nil, client_secret: nil, connected_at: nil)
    Rails.application.reloader.reload!

    post "/auth/handshake", headers: FRONT
    query = Rack::Utils.parse_query(URI.parse(response.location).query)

    assert_includes query["scope"].split, "masks:organizations"
  end

  private

    def sign_in
      get "/auth", headers: FRONT
      granted = issuer.authorize!(response.location, scopes: %w[openid profile email memberships])
      get "/auth/callback", params: { code: granted[:code], state: granted[:state] }, headers: FRONT

      assert_response :redirect
    end
end
