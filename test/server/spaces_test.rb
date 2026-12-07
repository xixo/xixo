require "test_helper"
require_relative "../support/machines"

class SpacesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include Machines

  SAVE = <<~GQL.freeze
    mutation($id: ID, $folderId: ID, $prompt: String!, $interval: Int, $runsOnId: ID, $movesPerRun: Int, $bytesPerRun: BigInt, $layout: String) {
      saveOrganizer(input: { id: $id, folderId: $folderId, prompt: $prompt, interval: $interval, runsOnId: $runsOnId, movesPerRun: $movesPerRun, bytesPerRun: $bytesPerRun, layout: $layout }) {
        organizer { id key prompt interval runsOn { key } movesPerRun bytesPerRun layout waiting paused folder { key space } }
      }
    }
  GQL
  REMOVE = "mutation($id: ID!) { removeOrganizer(input: { id: $id }) { removed } }".freeze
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

  test "an administrator sets up an organizer on any writable folder, Resources lists it, and its queue is decided by an operator" do
    listed = graphql(Grant::SCOPES, "{ resources { key space spacePossible charter { key } machine { spaces } } }").dig("data", "resources")
    assert_equal [ true, true, nil ], listed.find { |held| held["key"] == @space.key }.values_at("space", "spacePossible", "charter")
    assert_equal [ "/srv/xixo" ], listed.find { |held| held["key"] == "media" }.dig("machine", "spaces")
    assert_equal [ false, true ], listed.find { |held| held["key"] == "mac-desktop" }.values_at("space", "spacePossible")

    refused = graphql(Grant::SIGN_IN, SAVE, folderId: @space.id, prompt: "Screenshots by month.")
    assert_match(/only an administrator sets up an organizer/, refused.dig("errors", 0, "message"))
    assert_match(/prompt says how/, graphql(Grant::SCOPES, SAVE, folderId: @space.id, prompt: " ").dig("errors", 0, "message"))

    saved = graphql(Grant::SCOPES, SAVE, folderId: @space.id, prompt: "Screenshots by month.").dig("data", "saveOrganizer", "organizer")
    assert_equal [ "/organize-#{@space.key}", "Screenshots by month.", 3600, nil, 20, "2147483648", "", 0, false ],
                 saved.values_at("key", "prompt", "interval", "runsOn", "movesPerRun", "bytesPerRun", "layout", "waiting", "paused")
    assert_equal({ "key" => @space.key, "space" => true }, saved["folder"])
    Tenant.switch(@tenant) { assert_equal "bob", Feed.find(saved["id"]).schedule.speaks_for }

    desktop = Tenant.switch(@tenant) { Resource::Filesystem.find_by!(via_id: @mac.id) }
    laptop = graphql(Grant::SCOPES, SAVE, folderId: desktop.id, prompt: "Tidy the Desktop.").dig("data", "saveOrganizer", "organizer")
    assert_equal [ "mac-desktop", true ], laptop["folder"].values_at("key", "space")

    models = Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(key: "ollama-media", name: "Ollama on media",
                                         details: { "base_url" => "http://127.0.0.1:9", "models" => { "default" => "qwen3:8b" } })
    end
    again = graphql(Grant::SCOPES, SAVE, id: saved["id"], prompt: "Screenshots by year.", interval: 0, runsOnId: models.id,
                                         movesPerRun: 5, bytesPerRun: "524288000", layout: "year").dig("data", "saveOrganizer", "organizer")
    assert_equal [ saved["id"], "Screenshots by year.", nil, { "key" => "ollama-media" }, 5, "524288000", "year" ],
                 again.values_at("id", "prompt", "interval", "runsOn", "movesPerRun", "bytesPerRun", "layout")
    kept = graphql(Grant::SCOPES, SAVE, folderId: @space.id, prompt: "Screenshots by day.").dig("data", "saveOrganizer", "organizer")
    assert_equal [ saved["id"], nil, { "key" => "ollama-media" } ], kept.values_at("id", "interval", "runsOn")
    assert_match(/Layout is not included/, graphql(Grant::SCOPES, SAVE, id: saved["id"], prompt: "x", layout: "weekly").dig("errors", 0, "message"))
    assert_match(/no model server with id #{desktop.id}/, graphql(Grant::SCOPES, SAVE, id: saved["id"], prompt: "x", runsOnId: desktop.id).dig("errors", 0, "message"))

    edited = graphql(Grant::SIGN_IN, "mutation { saveFeed(input: { id: \"#{saved['id']}\", prompt: \"Move everything.\" }) { feed { id } } }")
    assert_match(/only an administrator changes an organizer/, edited.dig("errors", 0, "message"))
    ran = graphql(Grant::SIGN_IN, "mutation { runFeed(input: { id: \"#{saved['id']}\" }) { analysis { id } } }")
    assert_match(/only an administrator runs an organizer/, ran.dig("errors", 0, "message"))
    assert_equal saved["key"], graphql(Grant::SCOPES, "{ resources { key charter { key } } }").dig("data", "resources").find { |held| held["key"] == @space.key }.dig("charter", "key")

    organizers = graphql(Grant::SCOPES, "{ organizers { key folder { key } running failure sources } }").dig("data", "organizers")
    assert_equal [ [ saved["key"], @space.key ], [ laptop["key"], "mac-desktop" ] ], organizers.map { |held| [ held["key"], held.dig("folder", "key") ] }

    proposal = Tenant.switch(@tenant) { Proposal.propose!(space: @space, feed: @shot, into: "Screenshots", reason: "A screenshot.") }
    assert_equal 1, graphql(Grant::SCOPES, "{ organizers { waiting } }").dig("data", "organizers", 0, "waiting")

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

    waiting = Tenant.switch(@tenant) do
      later = Reference.discover!(resource: Resource::Filesystem.find_by!(via_id: @mac.id), locator: { "path" => "later.png" },
                                  locator_key: "later.png", mime: "image/png", title: "later.png").feed
      Proposal.propose!(space: @space, feed: later, into: "", reason: "Later.")
    end
    assert_match(/only an administrator removes an organizer/, graphql(Grant::SIGN_IN, REMOVE, id: saved["id"]).dig("errors", 0, "message"))
    assert_equal true, graphql(Grant::SCOPES, REMOVE, id: saved["id"]).dig("data", "removeOrganizer", "removed")
    assert_equal [ laptop["key"] ], graphql(Grant::SCOPES, "{ organizers { key } }").dig("data", "organizers").pluck("key")
    Tenant.switch(@tenant) do
      assert_not @space.reload.space?
      assert_equal [ "declined", "bob" ], waiting.reload.values_at(:status, :decided_by)
      assert_equal "returning", proposal.reload.status
    end
  end

  test "Organize… on a read-only folder sets up an organizer that copies from it into a writable one" do
    Tenant.switch(@tenant) do
      @mac.greeted!({ "folders" => [ "/Users/jon/Desktop" ], "writable" => [] }, session: "s3")
    end
    desktop = Tenant.switch(@tenant) { Resource::Filesystem.find_by!(via_id: @mac.id) }

    listed = graphql(Grant::SCOPES, "{ resources { key spacePossible copyable } }").dig("data", "resources")
    assert_equal [ false, true ], listed.find { |held| held["key"] == "mac-desktop" }.values_at("spacePossible", "copyable")
    assert_equal [ true, false ], listed.find { |held| held["key"] == @space.key }.values_at("spacePossible", "copyable")

    from = "mutation($folderId: ID, $fromId: ID) { saveOrganizer(input: { folderId: $folderId, fromId: $fromId, prompt: \"Copy in screenshots.\" }) { organizer { key sources } } }"
    assert_match(/fromId names the organized folder itself/, graphql(Grant::SCOPES, from, folderId: @space.id, fromId: @space.id).dig("errors", 0, "message"))
    assert_match(/only an administrator sets up an organizer/, graphql(Grant::SIGN_IN, from, folderId: @space.id, fromId: desktop.id).dig("errors", 0, "message"))
    Tenant.switch(@tenant) { assert_equal 0, Feed.where.not(space_id: nil).count }

    saved = graphql(Grant::SCOPES, from, folderId: @space.id, fromId: desktop.id).dig("data", "saveOrganizer", "organizer")
    assert_equal [ "/organize-#{@space.key}", [ "mac-desktop" ] ], saved.values_at("key", "sources")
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
