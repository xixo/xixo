require "test_helper"
require_relative "../../support/machines"

class ProposalTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Machines

  setup do
    @tenant = Tenant.create!(subdomain: "space-#{SecureRandom.hex(4)}", name: "Space")
    @mac = machine_on(@tenant, key: "mac", folders: [ "/Users/jon/Desktop" ])
    @media = machine_on(@tenant, key: "media", folders: [ "/srv/xixo" ])

    Tenant.switch(@tenant) do
      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [ "/srv/xixo" ], "spaces" => [ "/srv/xixo" ],
                        "details" => { "kind" => "server" } }, session: "s1")
      @mac.greeted!({ "folders" => [ "/Users/jon/Desktop" ], "writable" => [ "/Users/jon/Desktop" ] }, session: "s2")
      @space = Resource::Filesystem.find_by!(via_id: @media.id)
      @desktop = Resource::Filesystem.find_by!(via_id: @mac.id)
      @shot = Reference.discover!(resource: @desktop, locator: { "path" => "Screenshot 2026-11-29.png" }, locator_key: "Screenshot 2026-11-29.png",
                                  mime: "image/png", title: "Screenshot 2026-11-29.png").feed
      @kept = Reference.discover!(resource: @space, locator: { "path" => "Finance/2026/march.pdf" }, locator_key: "Finance/2026/march.pdf",
                                  mime: "application/pdf", title: "march.pdf").feed
    end
  end

  teardown { Current.reset }

  test "a folder named with :space in the link-up command is a space, and only a writable one" do
    Tenant.switch(@tenant) do
      assert_equal [ "/srv/xixo" ], @media.reload.spaces
      assert @space.space?
      assert_not @desktop.space?

      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [], "spaces" => [ "/srv/xixo" ] }, session: "s3")
      assert_equal [], @media.reload.spaces
    end
  end

  test "a charter is an address on a space, and the space tool proposes moves for a person to approve" do
    Tenant.switch(@tenant) do
      charter = Feed.new(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      assert charter.save, charter.errors.full_messages.to_sentence
      charter.create_schedule!(prompt: "Screenshots go under Screenshots by month.", speaks_for: "alice")
      assert_equal "alice", charter.schedule.run!.requested_by

      elsewhere = Feed.new(type: Feed::ADDRESS, key: "/elsewhere", space: @desktop)
      assert_not elsewhere.save
      assert_match(/not a folder a machine gave to xixo/, elsewhere.errors.full_messages.to_sentence)

      as(charter) do
        answered = Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key)
        assert_not answered.error?, answered.content.first[:text]
        looked = JSON.parse(answered.content.first[:text])
        assert_equal [ { "path" => "Finance/2026", "files" => 1 } ], looked["folders"]
        assert_equal [ @shot.id.to_s ], looked["files"].map { |held| held["id"] }
        assert_equal "Screenshot 2026-11-29.png", looked["files"].first["path"]

        proposed = JSON.parse(Tool::Space.call(server_context: {}, do: "propose", id: @shot.id.to_s, into: "/Screenshots/2026-11/",
                                               reason: "It is a screenshot from November.").content.first[:text])
        assert_equal "proposed", proposed["status"]

        again = Tool::Space.call(server_context: {}, do: "propose", id: @shot.id.to_s, into: "Screenshots", reason: "Second thoughts.")
        assert_not again.error?
        assert_equal 1, Proposal.count

        refused = Tool::Space.call(server_context: {}, do: "propose", id: @kept.id.to_s, into: "Finance", reason: "Already home.")
        assert refused.error?
        assert_match(/already lives in/, refused.content.first[:text])

        looked = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key).content.first[:text])
        assert_equal [], looked["files"]
      end

      held = Proposal.open.sole
      assert_equal [ "Screenshots", "Second thoughts.", @desktop.id, "Screenshot 2026-11-29.png" ],
                   [ held.into, held.reason, held.from_resource_id, held.from_path ]

      outside = Feed.create!(type: Feed::ADDRESS, key: "/plain")
      Current.acting_for = outside.id
      Current.grant = grant
      bare = Tool::Space.call(server_context: {}, do: "look")
      assert bare.error?
      assert_match(/only a charter run uses space/, bare.content.first[:text])
    end
  end

  test "approving a proposal starts a move of that file into the space, and declining leaves it" do
    Tenant.switch(@tenant) do
      held = Proposal.propose!(space: @space, feed: @shot, into: "Screenshots/2026-11", reason: "A screenshot.")

      assert_enqueued_with(job: PlanMoveJob) { held.approve!(grant) }
      held.reload
      assert_equal "moving", held.status
      assert_equal "alice", held.decided_by
      run = held.run
      assert_equal [ "move", @space.id, "Screenshots/2026-11", { "id" => [ @shot.id.to_s ] } ],
                   [ run.kind, run.resource_id, run.selector["into"], run.selector["feeds"] ]

      assert_raises(Resource::Refused) { held.approve!(grant) }

      other = Proposal.propose!(space: @space, feed: @kept.tap { |feed| feed.references.update_all(resource_id: @desktop.id) }, into: "", reason: "x")
      other.decline!(grant)
      assert_equal [ "declined", "alice" ], [ other.reload.status, other.decided_by ]
    end
  end

  private

    def grant(subject: "alice")
      Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => subject, "scope" => Grant::SCOPES.join(" ")))
    end

    def as(charter)
      Current.grant = charter.grant(scopes: Feed::FILING_SCOPES, speaking_for: "alice")
      Current.acting_for = charter.id
      yield
    ensure
      Current.grant = nil
      Current.acting_for = nil
    end
end
