require_relative "test_helper"

class EmbeddedIssuerTest < EmbeddedTest
  test "masks answers at /id on xixo's own origin" do
    get "/id/.well-known/openid-configuration"

    assert_response :success
    assert_equal ISSUER, response.parsed_body["issuer"]
    assert_equal "#{ISSUER}/token", response.parsed_body["token_endpoint"]
  end

  test "the authorization server metadata is also found where RFC 8414 puts it" do
    Masks::Server::WellKnown::PATHS.each do |path|
      get "#{path}/id"

      assert_response :success
      assert_equal ISSUER, response.parsed_body["issuer"], path
    end
  end

  test "the MCP endpoint names the embedded issuer as its authorization server" do
    get "/.well-known/oauth-protected-resource"

    assert_response :success
    assert_equal [ ISSUER ], response.parsed_body["authorization_servers"]
    assert_equal "#{ORIGIN}/mcp", response.parsed_body["resource"]
  end

  test "xixo names the same issuer masks does" do
    get "/id/.well-known/openid-configuration"

    assert_equal response.parsed_body["issuer"], Tenant.issuer_url(request)
  end

  test "xixo reads its issuer inside the process, with no socket" do
    discovery = Masks::Client::Issuer.new(ISSUER).discovery

    assert_equal ISSUER, discovery["issuer"]
    assert_equal "xixo", discovery.dig("tenant", "subdomain")
    assert_not_empty Masks::Client::Issuer.new(ISSUER).jwks["keys"]
  end

  test "only xixo's own origin is answered inside the process" do
    assert EmbeddedIssuer.serves?(URI("#{ISSUER}/token"))
    assert_not EmbeddedIssuer.serves?(URI("#{ORIGIN}/mcp"))
    assert_not EmbeddedIssuer.serves?(URI("#{ORIGIN}/identity"))

    ENV["XIXO_PUBLIC_ORIGIN"] = ORIGIN

    assert EmbeddedIssuer.serves?(URI("#{ISSUER}/token"))
    assert_not EmbeddedIssuer.serves?(URI("https://elsewhere.test/id/token"))
    assert_not EmbeddedIssuer.serves?(URI("http://xixo.test/id/token"))
    assert_not EmbeddedIssuer.serves?(URI("https://xixo.test:8443/id/token"))
  ensure
    ENV.delete("XIXO_PUBLIC_ORIGIN")
  end

  test "the sign-in page wears xixo's color and logo" do
    get "/id/login"

    assert_includes response.body, "--field: #{Tenant::BRAND};"
    assert_includes response.body, "auth-mark-logo"
  end

  test "the sign-in page loads xixo's stylesheet" do
    skip "this masks has no theme for every tenant" unless Masks::Server::Themes.const_defined?(:EVERY)

    get "/id/login"

    get response.body[%r{/id/themes/[0-9a-f]{32}\.css}]

    assert_response :success
    assert_includes response.body, "--field: #{Tenant::BRAND};"
  end

  test "masks keeps its session in a cookie of its own" do
    get "/id/login"

    assert_response :success
    assert cookies["_masks_session"].present?
  end

  test "masks' assets are served beside it" do
    get "/id/login"

    asset = response.body[%r{/masks-assets/[^"]+\.js}]

    assert asset, "the sign-in page names a script"

    get asset

    assert_response :success
  end
end
