require "test_helper"

class ServerBuildTest < ActionDispatch::IntegrationTest
  BUILD = "{ serverBuild { version migrationNote checkedAfterUpdate { version finishedAt checks { key ok says } } } }".freeze
  AHEAD = "99990101000000".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "build-#{SecureRandom.hex(4)}", name: "Build")
    connect!(@tenant)
    @pinned = Rails.configuration.xixo.tenant
  end

  teardown do
    Rails.configuration.xixo.tenant = @pinned
    ActiveRecord::Base.connection.execute("DELETE FROM schema_migrations WHERE version = '#{AHEAD}'")
  end

  test "an administrator reads the build the server runs and what xixo checked on it" do
    Tenant.switch(@tenant) do
      UpdateCheck.create!(version: SchemaRelease.version, started_at: 2.minutes.ago, finished_at: 1.minute.ago,
                          checks: [ { "key" => "database", "ok" => true, "says" => "The database answered." } ])
    end

    build = graphql(Grant::SCOPES, BUILD).dig("data", "serverBuild")

    assert_equal SchemaRelease.version, build["version"]
    assert_nil build["migrationNote"]
    assert_equal SchemaRelease.version, build.dig("checkedAfterUpdate", "version")
    assert_equal [ { "key" => "database", "ok" => true, "says" => "The database answered." } ], build.dig("checkedAfterUpdate", "checks")
  end

  test "a database migrated by a newer build is named" do
    ActiveRecord::Base.connection.execute("INSERT INTO schema_migrations (version) VALUES ('#{AHEAD}')")

    Rails.configuration.xixo.tenant = @tenant.subdomain
    build = graphql(Grant::SCOPES, BUILD).dig("data", "serverBuild")

    assert_match(/\AThe database holds 1 migration from a newer build/, build["migrationNote"])
    assert_nil build["checkedAfterUpdate"]
  end

  test "on a server with several tenants, no tenant's administrator reads about the shared database" do
    ActiveRecord::Base.connection.execute("INSERT INTO schema_migrations (version) VALUES ('#{AHEAD}')")

    build = graphql(Grant::SCOPES, BUILD).dig("data", "serverBuild")

    assert_equal SchemaRelease.version, build["version"]
    assert_nil build["migrationNote"]
  end

  test "a member sees nothing" do
    assert_nil graphql(Grant::SIGN_IN, BUILD).dig("data", "serverBuild")
  end

  private

    def graphql(scopes, query)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "bob", scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: query }, headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }

      response.parsed_body
    end
end
