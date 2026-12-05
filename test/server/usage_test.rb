require "test_helper"

class UsageQueryTest < ActionDispatch::IntegrationTest
  include McpClient

  USAGE = "{ usage(days: 7) { days asks searches searchesEmpty toolCalls added parked unsummarized } }".freeze

  setup do
    SearchIndex.reset!
    Rails.cache.clear
    @tenant = Tenant.create!(subdomain: "use-#{SecureRandom.hex(4)}", name: "Use")
    Tenant.switch(@tenant) do
      resource = Resource::S3.create!(key: "bucket", name: "Bucket", details: { "endpoint" => "http://127.0.0.1:1" })
      create_feed(mime: "application/pdf", title: "March invoice", locator_key: "invoices/march.pdf",
                  resource: resource, locator: { "bucket" => "bucket" })
    end
    SearchIndex.refresh!
  end

  test "searches in the app and through an agent are tallied, paging and listing are not, and the numbers need settings:read" do
    graphql(Grant::SCOPES, '{ search(query: "invoice") { total } }')
    graphql(Grant::SCOPES, '{ search(query: "nothing like this") { total } }')
    graphql(Grant::SCOPES, '{ search(query: "invoice", after: "999999") { total } }')
    graphql(Grant::SCOPES, '{ search(type: "xixo:file") { total } }')
    tool(@tenant, Grant::SCOPES, "search", query: "invoice")
    tool(@tenant, Grant::SCOPES, "search", query: "nothing like this either")

    held = graphql(Grant::SCOPES, USAGE).dig("data", "usage")
    assert_equal [ 7, 0, 4, 2, 2, 1, 0, 0 ], held.values_at("days", "asks", "searches", "searchesEmpty", "toolCalls", "added", "parked", "unsummarized")

    refused = graphql(Grant::SIGN_IN - [ "xixo:settings:read" ], USAGE)
    assert_nil refused.dig("data", "usage")
    assert refused["errors"].any?
  end

  private

    def graphql(scopes, query)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "bob", scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: query }, headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }

      response.parsed_body
    end
end
