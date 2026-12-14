require "test_helper"
require_relative "../support/machines"

class McpShowTest < ActionDispatch::IntegrationTest
  include McpClient
  include Machines

  COMMAND = %w[xixo:resources:read xixo:resources:command].freeze
  ADMIN = (COMMAND + %w[xixo:settings:admin]).freeze

  setup do
    @tenant = Tenant.create!(subdomain: "show-mcp-#{SecureRandom.hex(4)}", name: "Showing")
    @machine = machine_on(@tenant, key: "media", folders: [], operators: [ "test" ])
    Tenant.switch(@tenant) do
      @machine.greeted!({ "folders" => [ "/srv/data/Documents" ] }, session: SecureRandom.hex(4))
      @documents = Resource::Filesystem.find_by!(via_id: @machine.id)
    end
  end

  test "an administrator who operates the machine shows a folder to everyone and keeps it for the operators again" do
    shown = tool(@tenant, ADMIN, "resource", do: "show", key: "media-documents", input: { to: "everyone" })

    assert_equal({ "key" => "media-documents", "shown_to" => "everyone" }, shown)
    Tenant.switch(@tenant) { assert_not @documents.reload.for_operators? }

    kept = tool(@tenant, ADMIN, "resource", do: "show", key: "media-documents", input: { to: "operators" })

    assert_equal "operators", kept["shown_to"]
    Tenant.switch(@tenant) { assert @documents.reload.for_operators? }
  end

  test "an administrator asks the machine to share a folder writable, and a member or a bad input is refused" do
    shared = tool(@tenant, ADMIN, "resource", do: "share", key: "media-documents", input: { writable: true })

    assert_equal [ "media-documents", "media", "writable" ], shared.values_at("key", "machine", "asked")
    assert_match(/shows the change once the machine connects again/, shared["told"])

    told = ActionCable.server.pubsub.broadcasts(LinkChannel.broadcasting_for(@machine)).filter_map { |raw| JSON.parse(raw)["share"] }
    assert_equal [ { "folder" => "/srv/data/Documents", "writable" => true } ], told

    refused = call(@tenant, COMMAND, "tools/call", name: "resource", arguments: { do: "share", key: "media-documents", input: { writable: true } })
    vague = call(@tenant, ADMIN, "tools/call", name: "resource", arguments: { do: "share", key: "media-documents", input: { writable: "yes" } })

    assert_match(/only an administrator who operates media/, refused.dig("result", "content", 0, "text"))
    assert_match(/share takes input/, vague.dig("result", "content", 0, "text"))
  end

  test "a member is refused, and so is a place that is not a folder a machine shares" do
    refused = call(@tenant, COMMAND, "tools/call", name: "resource", arguments: {
      do: "show", key: "media-documents", input: { to: "everyone" }
    })
    machine = call(@tenant, ADMIN, "tools/call", name: "resource", arguments: { do: "show", key: "media", input: { to: "everyone" } })
    elsewhere = call(@tenant, ADMIN, "tools/call", name: "resource", arguments: { do: "show", key: "media-documents", input: { to: "me" } })

    assert_match(/only an administrator chooses who sees a folder/, refused.dig("result", "content", 0, "text"))
    assert_match(/media is not a folder a machine shares/, machine.dig("result", "content", 0, "text"))
    assert_match(/show takes input/, elsewhere.dig("result", "content", 0, "text"))
    Tenant.switch(@tenant) { assert @documents.reload.for_operators? }
  end
end
