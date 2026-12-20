require "test_helper"
require_relative "../support/machines"

class PassesTest < ActionDispatch::IntegrationTest
  include Machines

  READ = "xixo:catalog:read".freeze
  WRITE = "xixo:catalog:write".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "pass-#{SecureRandom.hex(4)}", name: "Passes")
    @other = Tenant.create!(subdomain: "pass-#{SecureRandom.hex(4)}", name: "Elsewhere")
    connect!(@tenant)
    connect!(@other)
  end

  test "a token held to a key opens the app's endpoints with a proof" do
    post "/graphql", params: { query: "{ __typename }" }, headers: proven("/graphql", "POST")

    assert_response :success
    assert_equal "Query", response.parsed_body.dig("data", "__typename")
  end

  test "a token held to a key is refused without a proof, as a bearer, and with a proof used twice" do
    headers = proven("/graphql", "POST")

    post "/graphql", params: { query: "{ __typename }" }, headers: headers.except("DPoP")
    assert_response :unauthorized

    bearer = headers["Authorization"].sub("DPoP", "Bearer")
    post "/graphql", params: { query: "{ __typename }" }, headers: headers.except("DPoP").merge("Authorization" => bearer)
    assert_response :unauthorized

    post "/graphql", params: { query: "{ __typename }" }, headers: headers
    assert_response :success
    post "/graphql", params: { query: "{ __typename }" }, headers: headers
    assert_response :unauthorized
    assert_equal "invalid_dpop_proof", response.parsed_body["error"]
  end

  test "a machine's token opens none of the app's endpoints" do
    token = machine_token(@tenant, client_id: "link-1")

    post "/graphql", params: { query: "{ __typename }" },
                     headers: { "HOST" => host, "Authorization" => "DPoP #{token}", "DPoP" => dpop_proof(token, url: "http://#{host}/graphql", method: "POST") }

    assert_response :unauthorized
  end

  test "a pass opens the one path it was made for, again and again, until it expires" do
    pass = pass_for("GET", "/references/1/content")

    2.times do
      get "/references/1/content", headers: { "HOST" => host, "Authorization" => pass }
      assert_response :not_found
    end
    head "/references/1/content", headers: { "HOST" => host, "Authorization" => pass }
    assert_response :not_found

    get "/references/2/content", headers: { "HOST" => host, "Authorization" => pass }
    assert_response :unauthorized

    post "/graphql", params: { query: "{ __typename }" }, headers: { "HOST" => host, "Authorization" => pass }
    assert_response :unauthorized

    travel 2.hours do
      get "/references/1/content", headers: { "HOST" => host, "Authorization" => pass }
      assert_response :unauthorized
    end
  end

  test "an upload pass uploads and reads nothing" do
    pass = pass_for("POST", "/uploads")

    post "/uploads", headers: { "HOST" => host, "Authorization" => pass }
    assert_response :unprocessable_content
    assert_equal "no file was sent", response.parsed_body["error"]

    get "/uploads", headers: { "HOST" => host, "Authorization" => pass, "Accept" => "application/json" }
    assert_not_equal 200, response.status
    get "/references/1/content", headers: { "HOST" => host, "Authorization" => pass }
    assert_response :unauthorized
  end

  test "a share pass shares" do
    pass = pass_for("POST", "/share")

    post "/share", headers: { "HOST" => host, "Authorization" => pass, "Accept" => "application/json" }
    assert_response :success
    assert_equal "nothing", response.parsed_body["shared"]

    post "/uploads", headers: { "HOST" => host, "Authorization" => pass }
    assert_response :unauthorized
  end

  test "a pass opens nothing at another xixo" do
    pass = pass_for("GET", "/references/1/content")

    get "/references/1/content", headers: { "HOST" => host(@other), "Authorization" => pass }

    assert_response :unauthorized
  end

  test "a changed pass opens nothing" do
    pass = pass_for("GET", "/references/1/content")

    get "/references/1/content", headers: { "HOST" => host, "Authorization" => "#{pass[0..-4]}aaa" }

    assert_response :unauthorized
  end

  test "a pass is made only for content, uploads, and shares, by a token with the scope, and never by another pass" do
    ask "POST", "/graphql"
    assert_response :unprocessable_content
    ask "GET", "/references/1/content/../../graphql"
    assert_response :unprocessable_content
    ask "GET", "/references/1/content\n"
    assert_response :unprocessable_content
    ask "GET", "/references/1/content", scopes: [ WRITE ]
    assert_response :forbidden
    ask "POST", "/uploads", scopes: [ READ ]
    assert_response :forbidden

    post "/passes", params: { method: "POST", path: "/uploads" },
                    headers: { "HOST" => host, "Authorization" => pass_for("POST", "/uploads") }
    assert_response :unauthorized
  end

  test "the metadata names where a pass comes from" do
    get "/.well-known/oauth-protected-resource", headers: { "HOST" => host }

    assert_equal "http://#{host}/passes", response.parsed_body["pass_endpoint"]
  end

  private

    def host(tenant = @tenant)
      "#{tenant.subdomain}.xixo.test"
    end

    def proven(path, method, scopes: [ READ, WRITE ])
      token = machine_token(@tenant, client_id: "app-1", subject: "ada", scopes: scopes)

      { "HOST" => host, "Authorization" => "DPoP #{token}", "DPoP" => dpop_proof(token, url: "http://#{host}#{path}", method: method) }
    end

    def ask(method, path, **options)
      post "/passes", params: { method: method, path: path }, headers: proven("/passes", "POST", **options)
    end

    def pass_for(method, path)
      ask method, path
      assert_response :created
      assert_equal "no-store", response.headers["Cache-Control"]

      response.parsed_body["authorization"]
    end
end
