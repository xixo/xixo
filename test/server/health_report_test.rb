require "test_helper"

class HealthReportTest < ActionDispatch::IntegrationTest
  HEALTH = "query($days: Int) { health(days: $days) { checks { name passing detail } measures { name label points { at value } } } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "health-#{SecureRandom.hex(4)}", name: "Health")
    connect!(@tenant)
    Tenant.switch(@tenant) do
      now = Time.current.beginning_of_hour
      [ [ "finished", "", 2, 1 ], [ "finished", "", 3, 2 ], [ "model_calls", "small", 2, 4 ], [ "model_seconds", "small", 2, 6 ] ].each do |name, label, ago, value|
        Measure.create!(name: name, label: label, hour: now - ago.hours, value: value)
      end
    end
  end

  test "an administrator reads the checks and the measures" do
    held = graphql(Grant::SCOPES).dig("data", "health")

    assert_includes held["checks"], { "name" => "database", "passing" => true, "detail" => nil }
    measures = held["measures"].to_h { |measure| [ measure["name"], measure["points"].map { |point| point["value"] } ] }
    assert_equal({ "finished" => [ 2.0, 1.0 ], "model_calls" => [ 4.0 ], "model_seconds" => [ 1.5 ] }, measures)
  end

  test "a machine that is away is named, and fails the check only when none is connected" do
    Tenant.switch(@tenant) do
      away = Struct.new(:name) { def connected? = false }.new("laptop")
      near = Struct.new(:name) { def connected? = true }.new("shed")
      report = Health::Report.new(1)
      told = ->(*all) { report.send(:check, "machines", all, all.reject(&:connected?)) { |names| "#{names} not connected." } }

      assert_equal [ true, "laptop is not connected." ], told.call(near, away).then { |check| [ check.passing, check.detail ] }
      assert_equal false, told.call(away).passing
      assert_nil told.call(near).detail
      assert_nil told.call
    end
  end

  test "a month is one value a day" do
    held = graphql(Grant::SCOPES, days: 30).dig("data", "health", "measures").find { |measure| measure["name"] == "finished" }
    assert_equal 3.0, held["points"].sum { |point| point["value"] }
  end

  test "a member reads nothing" do
    answered = graphql(Grant::SIGN_IN)
    assert answered.key?("data")
    assert_nil answered.dig("data", "health")
  end

  test "only the offered spans are answered" do
    assert_predicate graphql(Grant::SCOPES, days: 5)["errors"], :present?
  end

  private

    def graphql(scopes, **variables)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "bob", scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: HEALTH, variables: variables }, as: :json,
                       headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }
      response.parsed_body
    end
end
