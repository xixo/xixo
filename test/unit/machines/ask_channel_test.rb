require "test_helper"
require_relative "../../support/machines"

class AskChannelTest < ActionCable::Channel::TestCase
  include Machines

  tests AskChannel

  setup do
    @tenant = Tenant.create!(subdomain: "asks-#{SecureRandom.hex(4)}", name: "Asks")
    @machine = asking_machine
  end

  test "the person who linked the machine opens a program, and what they type reaches only that machine" do
    other = asking_machine("other")
    subscribe_with(ticket)
    assert subscription.confirmed?

    perform :open, cols: 120, rows: 9000
    perform :type, data: "aGk=", seq: 0
    perform :finish

    open, typed, finished = asked
    assert_equal({ "do" => "open", "tool" => "claude", "cols" => 120, "rows" => 300 }, open.except("id"))
    assert_match LinkExchange::UUID, open["id"]
    assert_equal({ "id" => open["id"], "do" => "type", "data" => "aGk=", "seq" => 0 }, typed)
    assert_equal "end", finished["do"]
    assert_empty broadcasts(AskChannel.asked(other))

    event = Tenant.switch(@tenant) { AuditEvent.newest_first.first }
    assert_equal "ask_with", event.action
    assert_equal "opened claude on box", event.told
  end

  test "a question goes along with the program that opens" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24, question: "q" * 3000
    assert_equal "q" * 2000, asked.first["question"]

    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24, question: { "a" => 1 }
    assert_not asked.last.key?("question")
  end

  test "nothing typed or shown is kept in the clear" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24
    perform :type, data: "c2VjcmV0", seq: 0

    assert_not_includes broadcasts(AskChannel.asked(@machine)).join, "c2VjcmV0"
  end

  test "a machine answers only its own sessions, and only with what a session says" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24
    id = asked.first["id"]
    heard = AskChannel.heard(@machine, id)

    AskChannel.told(asking_machine("other"), { "id" => id, "event" => "data", "seq" => 0, "data" => "eA==" })
    AskChannel.told(@machine, { "id" => id, "event" => "lapsed" })
    AskChannel.told(@machine, { "id" => "#{id}:x", "event" => "data", "data" => "eA==" })
    AskChannel.told(@machine, { "id" => id, "event" => "data", "data" => "x" * 70.kilobytes })
    assert_empty broadcasts(heard)

    AskChannel.told(@machine, { "id" => id, "event" => "data", "seq" => 3, "data" => "eA==" })
    assert_equal [ { "event" => "data", "seq" => 3, "data" => "eA==" } ], opened(heard)
  end

  test "a ticket admits only the person it was made for, on their tenant, while asking stays on" do
    held = ticket

    assert_refused held, subject: "bob"
    assert_refused nil
    assert_refused "nonsense"

    elsewhere = Tenant.create!(subdomain: "asks-#{SecureRandom.hex(4)}", name: "Elsewhere")
    stub_connection(tenant: elsewhere, grant: grant_for(elsewhere, "alice"), machine: nil)
    subscribe(ticket: held)
    assert subscription.rejected?

    reports("on" => false, "found" => [ "claude" ])
    assert_refused held

    reports("on" => true, "found" => [ "claude" ])
    travel(Resource::Machine::Asks::TICKET_LASTS + 1.second) { assert_refused held }
  end

  test "only the person who linked the machine gets a ticket, and an administrator who did not is refused" do
    Tenant.switch(@tenant) do
      assert @machine.asked_by?(grant_for(@tenant, "alice"))
      assert_not @machine.asked_by?(grant_for(@tenant, "bob"))
      assert_not @machine.asked_by?(grant_for(@tenant, "alice", scopes: %w[xixo:resources:read]))
      assert_not @machine.asked_by?(grant_for(@tenant, "alice", agent: true))
      assert_raises(Resource::Refused) { @machine.ticket!("claude", grant_for(@tenant, "bob")) }
      assert_raises(Resource::Refused) { @machine.ticket!("bash", grant_for(@tenant, "alice")) }
      assert_raises(Resource::Refused) { @machine.ticket!("codex", grant_for(@tenant, "alice")) }

      @machine.update!(details: @machine.details.merge("operators" => [ "bob" ]))
      assert_not @machine.asked_by?(grant_for(@tenant, "alice"))
    end
  end

  test "a session that stops renewing lapses, and the machine is told it was left" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24

    travel(2.minutes) { perform :renew, ticket: ticket }
    travel(4.minutes) { subscription.send(:lapse) }
    assert_empty transmissions

    travel(6.minutes) { subscription.send(:lapse) }
    assert_equal [ { "event" => "lapsed" } ], transmissions
    assert_equal "leave", asked.last["do"]

    perform :type, data: "eA==", seq: 1
    assert_equal "leave", asked.last["do"]
  end

  test "a bad ticket on renewal ends the session at once" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24
    perform :renew, ticket: "nonsense"

    assert_equal [ { "event" => "lapsed" } ], transmissions
  end

  test "a machine's hello names only the programs xixo knows" do
    said = Resource::Machine::Hello.from("asks" => { "on" => true, "found" => [ "bash", "codex", "claude", 4 ],
                                                     "dev" => [ "relative", 4, "/a\nb", "/Users/jon/code" ] })
    assert_equal({ "on" => true, "found" => %w[codex claude], "dev" => [ "/Users/jon/code" ] }, said["asks"])
    assert_nil Resource::Machine::Hello.from({})["asks"]
  end

  test "dev mode opens only for an administrator, in a folder the machine turned it on for" do
    reports({ "on" => true, "found" => [ "claude" ], "dev" => [ "/Users/jon/code" ] })
    member = grant_for(@tenant, "alice", scopes: Grant::SIGN_IN)
    admin = grant_for(@tenant, "alice")

    held = Tenant.switch(@tenant) do
      @machine.reload
      assert_raises(Grant::Denied) { @machine.ticket!("claude", member, folder: "/Users/jon/code") }
      assert_raises(Resource::Refused) { @machine.ticket!("claude", admin, folder: "/Users/jon") }
      assert_raises(Resource::Refused) { @machine.ticket!("claude", grant_for(@tenant, "bob"), folder: "/Users/jon/code") }
      @machine.ticket!("claude", admin, folder: "/Users/jon/code")
    end

    stub_connection(tenant: @tenant, grant: member, machine: nil)
    subscribe(ticket: held)
    assert subscription.rejected?

    subscribe_with(held)
    perform :open, cols: 80, rows: 24, folder: "/etc"
    assert_equal "/Users/jon/code", asked.last["folder"]
    assert_equal "opened claude on box in dev mode in /Users/jon/code",
                 Tenant.switch(@tenant) { AuditEvent.newest_first.first.told }

    perform :renew, ticket: ticket
    assert_equal [ { "event" => "lapsed" } ], transmissions
  end

  test "asking without dev mode names no folder, whatever the browser says" do
    subscribe_with(ticket)
    perform :open, cols: 80, rows: 24, folder: "/Users/jon/code"
    assert_not asked.last.key?("folder")
  end

  private

    def asking_machine(key = "box")
      machine_on(@tenant, key: key).tap { |machine| reports({ "on" => true, "found" => [ "claude" ] }, machine) }
    end

    def reports(asks, machine = @machine)
      Tenant.switch(@tenant) do
        machine.reload.update!(details: machine.details.merge(
          "approved" => { "by" => "alice" }, "machine" => machine.details["machine"].merge("asks" => asks)
        ))
      end
    end

    def grant_for(tenant, subject, scopes: Grant::SCOPES, agent: false)
      token = issuer.mint(subdomain: tenant.subdomain, subject: subject, scopes: scopes,
                          audience: "http://#{tenant.subdomain}.xixo.test/mcp")
      claims = Masks::Rails.config.resource_server_for(ActionDispatch::TestRequest.create("HTTP_HOST" => "#{tenant.subdomain}.xixo.test"))
                             .authenticate("Bearer #{token}")

      Grant.new(tenant: tenant, claims: claims, agent: agent, speaking_for: (subject if agent))
    end

    def ticket
      Tenant.switch(@tenant) { @machine.reload.ticket!("claude", grant_for(@tenant, "alice")) }
    end

    def subscribe_with(ticket, subject: "alice")
      stub_connection(tenant: @tenant, grant: grant_for(@tenant, subject), machine: nil)
      subscribe(ticket: ticket)
    end

    def assert_refused(ticket, subject: "alice")
      subscribe_with(ticket, subject: subject)
      assert subscription.rejected?
    end

    def asked
      opened(AskChannel.asked(@machine)).map { |message| message["ask"] }
    end

    def opened(stream)
      broadcasts(stream).map { |message| AskChannel::Sealed.decode(message) }
    end
end
