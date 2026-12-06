require "test_helper"
require_relative "../support/machines"

class SpacesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include Machines

  SAVE = <<~GQL.freeze
    mutation($spaceId: ID, $id: ID, $prompt: String, $interval: Int, $organizes: Boolean, $movesPerRun: Int, $bytesPerRun: BigInt, $layout: String, $key: String) {
      saveFeed(input: { spaceId: $spaceId, id: $id, prompt: $prompt, interval: $interval, organizes: $organizes, movesPerRun: $movesPerRun, bytesPerRun: $bytesPerRun, layout: $layout, key: $key }) {
        feed { id key title spaceId schedule { prompt interval organizes movesPerRun bytesPerRun layout } }
      }
    }
  GQL
  DECIDE = "mutation($id: ID!, $approve: Boolean!) { decideProposal(input: { id: $id, approve: $approve }) { proposal { id status run { id status } } } }".freeze
  UNDO = "mutation($id: ID!) { undoProposal(input: { id: $id }) { proposal { id status } } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "spaces-#{SecureRandom.hex(4)}", name: "Spaces")
    @mac = machine_on(@tenant, key: "mac", folders: [ "/Users/jon/Desktop" ], operators: [ "bob" ])
    @media = machine_on(@tenant, key: "media", folders: [ "/srv/xixo" ], operators: [ "bob" ])

    Tenant.switch(@tenant) do
      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [ "/srv/xixo" ], "details" => { "kind" => "server" } }, session: "s1")
      @mac.greeted!({ "folders" => [ "/Users/jon/Desktop" ], "writable" => [ "/Users/jon/Desktop" ] }, session: "s2")
      @space = Resource::Filesystem.find_by!(via_id: @media.id).space!(true, grant: Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" "))))
      desktop = Resource::Filesystem.find_by!(via_id: @mac.id)
      @shot = Reference.discover!(resource: desktop, locator: { "path" => "shot.png" }, locator_key: "shot.png",
                                  mime: "image/png", title: "shot.png").feed
    end
  end

  SPACE = "mutation($id: ID!, $space: Boolean!) { setSpace(input: { id: $id, space: $space }) { resource { key space } } }".freeze

  test "the card says which folder is a space, an administrator writes its charter, and the queue is decided by an operator" do
    listed = graphql(Grant::SCOPES, "{ resources { key space charter { key } machine { spaces } } }").dig("data", "resources")
    assert_equal [ true, nil ], listed.find { |held| held["key"] == @space.key }.values_at("space", "charter")
    assert_equal [ "/srv/xixo" ], listed.find { |held| held["key"] == "media" }.dig("machine", "spaces")

    desktop = Tenant.switch(@tenant) { Resource::Filesystem.find_by!(via_id: @mac.id) }
    assert_match(/does not keep files/, graphql(Grant::SCOPES, SPACE, id: desktop.id, space: true).dig("errors", 0, "message"))
    assert_match(/only an administrator/, graphql(Grant::SIGN_IN, SPACE, id: @space.id, space: false).dig("errors", 0, "message"))
    assert_equal false, graphql(Grant::SCOPES, SPACE, id: @space.id, space: false).dig("data", "setSpace", "resource", "space")
    assert_equal true, graphql(Grant::SCOPES, SPACE, id: @space.id, space: true).dig("data", "setSpace", "resource", "space")

    refused = graphql(Grant::SIGN_IN, SAVE, spaceId: @space.id, prompt: "Screenshots by month.")
    assert_match(/only an administrator writes a space's charter/, refused.dig("errors", 0, "message"))

    saved = graphql(Grant::SCOPES, SAVE, spaceId: @space.id, prompt: "Screenshots by month.", interval: 3600).dig("data", "saveFeed", "feed")
    assert_equal [ "/space-#{@space.key}", "Charter for #{@space.name}", @space.id.to_s ], saved.values_at("key", "title", "spaceId")
    assert_equal [ "Screenshots by month.", 3600 ], saved["schedule"].values_at("prompt", "interval")
    Tenant.switch(@tenant) { assert_equal "bob", Feed.find(saved["id"]).schedule.speaks_for }

    assert_equal [ false, 20, "2147483648", "" ], saved["schedule"].values_at("organizes", "movesPerRun", "bytesPerRun", "layout")

    again = graphql(Grant::SCOPES, SAVE, spaceId: @space.id, id: saved["id"], prompt: "Screenshots by year.", interval: 0,
                                         organizes: true, movesPerRun: 5, bytesPerRun: "524288000", layout: "year").dig("data", "saveFeed", "feed")
    assert_equal [ saved["id"], "Screenshots by year.", nil ], [ again["id"], *again["schedule"].values_at("prompt", "interval") ]
    assert_equal [ true, 5, "524288000", "year" ], again["schedule"].values_at("organizes", "movesPerRun", "bytesPerRun", "layout")
    assert_match(/Layout is not included/, graphql(Grant::SCOPES, SAVE, id: saved["id"], layout: "weekly").dig("errors", 0, "message"))

    plain = graphql(Grant::SCOPES, SAVE, key: "/plain", prompt: "A plain address.", organizes: true)
    assert_match(/only a charter organizes/, plain.dig("errors", 0, "message"))

    edited = graphql(Grant::SIGN_IN, SAVE, id: saved["id"], prompt: "Move everything.", organizes: true)
    assert_match(/only an administrator writes a space's charter/, edited.dig("errors", 0, "message"))
    ran = graphql(Grant::SIGN_IN, "mutation { runFeed(input: { id: \"#{saved['id']}\" }) { analysis { id } } }")
    assert_match(/only an administrator runs a space's charter/, ran.dig("errors", 0, "message"))
    assert_equal saved["key"], graphql(Grant::SCOPES, "{ resources { key charter { key } } }").dig("data", "resources").find { |held| held["key"] == @space.key }.dig("charter", "key")

    proposal = Tenant.switch(@tenant) { Proposal.propose!(space: @space, feed: @shot, into: "Screenshots", reason: "A screenshot.") }

    held = graphql(Grant::SCOPES, "{ proposals(spaceId: \"#{@space.id}\") { id status kind into twinPath reason fromKey fromPath feed { key } } }").dig("data", "proposals")
    assert_equal [ [ proposal.id.to_s, "proposed", "move", "Screenshots/#{Time.current.year}", nil, "A screenshot.", "mac-desktop", "shot.png", { "key" => "shot.png" } ] ],
                  held.map(&:values)

    denied = graphql(Grant::SIGN_IN - [ "xixo:resources:command" ], DECIDE, id: proposal.id, approve: true)
    assert denied["errors"].any?

    decided = graphql(Grant::SCOPES, DECIDE, id: proposal.id, approve: true).dig("data", "decideProposal", "proposal")
    assert_equal "moving", decided["status"]
    assert_equal "queued", decided.dig("run", "status")
    Tenant.switch(@tenant) do
      assert_equal [ "decide_proposal", { "proposal" => proposal.id.to_s, "space" => @space.key, "kind" => "move", "into" => "Screenshots/#{Time.current.year}", "approve" => true } ],
                   AuditEvent.where(channel: "graphql").last.values_at(:action, :arguments)
    end

    twice = graphql(Grant::SCOPES, DECIDE, id: proposal.id, approve: false)
    assert_match(/already moving/, twice.dig("errors", 0, "message"))

    undone = graphql(Grant::SCOPES, UNDO, id: proposal.id)
    assert_match(/only a finished move goes back/, undone.dig("errors", 0, "message"))

    Tenant.switch(@tenant) do
      proposal.update_columns(status: "done", decided_at: 1.day.ago)
      @shot.references.update_all(resource_id: @space.id, locator_key: "Screenshots/shot.png")
    end
    listed = graphql(Grant::SCOPES, "{ proposals(spaceId: \"#{@space.id}\") { undoable undoUntil } }").dig("data", "proposals", 0)
    assert_equal true, listed["undoable"]
    assert listed["undoUntil"].present?

    assert graphql(Grant::SIGN_IN - [ "xixo:resources:command" ], UNDO, id: proposal.id)["errors"].any?
    undone = graphql(Grant::SCOPES, UNDO, id: proposal.id).dig("data", "undoProposal", "proposal")
    assert_equal "returning", undone["status"]
    Tenant.switch(@tenant) do
      event = AuditEvent.where(channel: "graphql").last
      assert_equal [ "undo_proposal", "mac-desktop", "shot.png" ], [ event.action, *event.arguments.values_at("from", "path") ]
    end
  end

  private

    def graphql(scopes, query, **variables)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "bob", scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: query, variables: variables.to_json },
                       headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }

      response.parsed_body
    end
end
