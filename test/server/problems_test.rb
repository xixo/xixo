require "test_helper"

class ProblemsTest < ActionDispatch::IntegrationTest
  PROBLEMS = "query($closed: Boolean) { problems(closed: $closed) { kind title cause errorClass message times closedAt } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "problems-#{SecureRandom.hex(4)}", name: "Problems")
    connect!(@tenant)
    now = Time.current
    Tenant.switch(@tenant) do
      Problem.create!(signature: "a", kind: "error", error_class: "RuntimeError", message: "m", place: "app/x.rb:1:in 'Thing#go'",
                      times: 4, first_at: now, last_at: now)
      Problem.create!(signature: "b", kind: "check", title: "Stuck", cause: "c", first_at: now, last_at: now, closed_at: now)
    end
  end

  test "an administrator reads the open problems, and the closed ones apart" do
    open = graphql(Grant::SCOPES).dig("data", "problems")
    assert_equal [ [ "error", "RuntimeError in Thing#go", nil, 4 ] ], open.map { |held| held.values_at("kind", "title", "cause", "times") }

    closed = graphql(Grant::SCOPES, closed: true).dig("data", "problems")
    assert_equal [ [ "check", "Stuck" ] ], closed.map { |held| held.values_at("kind", "title") }
  end

  test "a member reads none" do
    assert_nil graphql(Grant::SIGN_IN).dig("data", "problems")
  end

  private

    def graphql(scopes, **variables)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "bob", scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: PROBLEMS, variables: variables }, as: :json,
                       headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }

      response.parsed_body
    end
end
