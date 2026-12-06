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
      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [ "/srv/xixo" ], "details" => { "kind" => "server" } }, session: "s1")
      @mac.greeted!({ "folders" => [ "/Users/jon/Desktop" ], "writable" => [ "/Users/jon/Desktop" ] }, session: "s2")
      @space = Resource::Filesystem.find_by!(via_id: @media.id).space!(true, grant: Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" "))))
      @desktop = Resource::Filesystem.find_by!(via_id: @mac.id)
      @shot = Reference.discover!(resource: @desktop, locator: { "path" => "Screenshot 2026-11-29.png" }, locator_key: "Screenshot 2026-11-29.png",
                                  mime: "image/png", title: "Screenshot 2026-11-29.png").feed
      @kept = Reference.discover!(resource: @space, locator: { "path" => "Finance/2026/march.pdf" }, locator_key: "Finance/2026/march.pdf",
                                  mime: "application/pdf", title: "march.pdf").feed
    end
  end

  teardown { Current.reset }

  test "an administrator makes a writable folder on a machine that keeps files into a space, and a read-only one is refused" do
    Tenant.switch(@tenant) do
      assert_equal [ "/srv/xixo" ], @media.reload.spaces
      assert @space.space?
      assert_not @desktop.space?

      refused = assert_raises(Resource::Refused) { @desktop.space!(true, grant: grant) }
      assert_match(/does not keep files/, refused.message)
      refused = assert_raises(Resource::Refused) { @space.space!(true, grant: grant(subject: "carol", scopes: Grant::SIGN_IN)) }
      assert_match(/only an administrator/, refused.message)

      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [], "details" => { "kind" => "server" } }, session: "s3")
      assert_not @space.reload.space?
      assert_equal [], @media.reload.spaces
      assert_match(/read-only/, assert_raises(Resource::Refused) { @space.space!(true, grant: grant) }.message)

      @media.greeted!({ "folders" => [ "/srv/xixo" ], "writable" => [ "/srv/xixo" ], "details" => { "kind" => "server" } }, session: "s4")
      assert @space.reload.space?
      @space.space!(false, grant: grant)
      assert_not @space.reload.space?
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

  test "a proposal settles after its move, is declined after the folder stops being a space, and is refused for a file on the space's machine" do
    Tenant.switch(@tenant) do
      moved = Proposal.propose!(space: @space, feed: @shot, into: "Screenshots", reason: "A screenshot.")
      moved.update_columns(status: "moving", run_id: Run.start!(kind: "move", resource: @space, selector: {}, deadline: 1.hour.from_now).id)
      moved.run.update_columns(status: "done")
      @shot.references.update_all(resource_id: @space.id, locator_key: "Screenshots/Screenshot 2026-11-29.png")
      assert_equal "done", moved.settle!.status

      later = Reference.discover!(resource: @desktop, locator: { "path" => "later.png" }, locator_key: "later.png", mime: "image/png", title: "later.png").feed
      waiting = Proposal.propose!(space: @space, feed: later, into: "", reason: "Later.")
      @space.space!(false, grant: grant)
      assert_equal "declined", waiting.decline!(grant).status

      @space.space!(true, grant: grant)
      @media.update!(details: @media.details.merge("machine" => @media.machine.merge("folders" => [ "/srv/xixo", "/srv/inbox" ], "writable" => [ "/srv/xixo" ])))
      inside = Resource::Filesystem.create!(key: "media-inbox", details: { "folder" => "/srv/inbox" }, via: @media.reload)
      near = Reference.discover!(resource: inside, locator: { "path" => "near.png" }, locator_key: "near.png", mime: "image/png", title: "near.png").feed
      refused = assert_raises(ActiveRecord::RecordInvalid) { Proposal.propose!(space: @space, feed: near, into: "", reason: "Near.") }
      assert_match(/lives on media already, and a move carries files from one machine to another/, refused.message)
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

  test "a charter set to organize starts each move as it proposes it, up to the run's caps, and the rest wait for a person" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Everything from the Desktop.", speaks_for: "alice", organizes: true, moves_per_run: 2,
                               bytes_per_run: 1.megabyte)
      run = charter.analyses.create!(cause: "schedule", status: "running")
      desktop = @desktop
      small = (1..3).map do |n|
        Reference.discover!(resource: desktop, locator: { "path" => "note#{n}.txt", "size" => 100 }, locator_key: "note#{n}.txt",
                            mime: "text/plain", title: "note#{n}.txt").feed
      end
      big = Reference.discover!(resource: desktop, locator: { "path" => "film.mov", "size" => 2.megabytes }, locator_key: "film.mov",
                                mime: "video/quicktime", title: "film.mov").feed

      as(charter, analysis: run) do
        first = propose(small[0], "Notes")
        assert_equal [ "moving", "the space organizes, so the move started" ], first.values_at("status", "note")
        assert first["run"].present?

        heavy = propose(big, "Films")
        assert_equal "proposed", heavy["status"]
        assert_match(/bytes, the space's cap/, heavy["note"])

        second = propose(small[1], "Notes")
        assert_equal "moving", second["status"]

        third = propose(small[2], "Notes")
        assert_equal "proposed", third["status"]
        assert_match(/moved its 2 files, the space's cap/, third["note"])
      end

      assert_equal [ "moving", "proposed", "moving", "proposed" ], Proposal.order(:id).pluck(:status)
      assert_equal [ Proposal::CHARTER, Proposal::CHARTER ], Proposal.where(status: "moving").pluck(:decided_by)
      assert_equal 2, Run.where(kind: "move").count
      assert_equal [ 100, 2.megabytes, 100, 100 ], Proposal.order(:id).pluck(:size)
    end
  end

  test "a space learns its sources from the charter's looks, and a file arriving in one is put to the charter a little later" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Screenshots from the Desktop.", speaks_for: "alice")

      as(charter) { Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key) }
      assert_equal [ @desktop.id.to_s ], charter.schedule.reload.source_ids

      fresh = nil
      assert_enqueued_with(job: OrganizeArrivalsJob, args: [ charter.schedule.id ]) do
        fresh = Reference.discover!(resource: @desktop, locator: { "path" => "Screenshot 2026-12-05.png", "size" => 10 }, locator_key: "Screenshot 2026-12-05.png",
                                    mime: "image/png", title: "Screenshot 2026-12-05.png").feed
      end
      assert_equal [ fresh.id.to_s ], charter.schedule.reload.arrived

      assert_no_enqueued_jobs(only: OrganizeArrivalsJob) do
        Reference.discover!(resource: @desktop, locator: { "path" => "later.png" }, locator_key: "later.png", mime: "image/png", title: "later.png")
        Reference.discover!(resource: @space, locator: { "path" => "Kept/inside.png" }, locator_key: "Kept/inside.png", mime: "image/png", title: "inside.png")
      end
      assert_equal 2, charter.schedule.reload.arrived.size

      charter.schedule.update_columns(arrivals_noticed_at: 10.minutes.ago)
      assert_enqueued_with(job: OrganizeArrivalsJob, args: [ charter.schedule.id ]) do
        Reference.discover!(resource: @desktop, locator: { "path" => "stuck.png" }, locator_key: "stuck.png", mime: "image/png", title: "stuck.png")
      end
      assert_equal 3, charter.schedule.reload.arrived.size
      charter.schedule.update_columns(arrived: charter.schedule.arrived + (1..50).map { |n| "9#{n}" })
      clear_enqueued_jobs

      assert_enqueued_with(job: OrganizeArrivalsJob, args: [ charter.schedule.id ]) { OrganizeArrivalsJob.perform_now(charter.schedule.id) }
      held = charter.analyses.order(:id).last
      assert_equal 40, held.step_result(Schedule::ARRIVED).size
      assert_equal 13, charter.schedule.reload.arrived.size
      assert_nil charter.schedule.arrivals_noticed_at
      charter.schedule.update_columns(arrived: [ fresh.id.to_s, charter.schedule.arrived.last ])
      held.update_columns(status: "done", finished_at: Time.current)

      assert_enqueued_with(job: AnalyzeFeedJob) { OrganizeArrivalsJob.perform_now(charter.schedule.id) }
      held = charter.analyses.order(:id).last
      assert_equal [ "arrival", "alice" ], [ held.cause, held.requested_by ]
      assert_equal 2, held.step_result(Schedule::ARRIVED).size
      assert_equal [], charter.schedule.reload.arrived

      Current.grant = charter.grant(scopes: Feed::FILING_SCOPES, speaking_for: "alice")
      told = AnalyzeFeedJob.new(@tenant.id, charter.id, held.id).send(:asked, charter.reload)
      assert_match(/These files just arrived/, told)
      assert_match(/id #{fresh.id}, mac-desktop:Screenshot 2026-12-05.png, image\/png/, told)
      assert_match(/Screenshots from the Desktop\./, told)
    end
  end

  private

    def propose(feed, into)
      JSON.parse(Tool::Space.call(server_context: {}, do: "propose", id: feed.id.to_s, into: into, reason: "It belongs there.").content.first[:text])
    end

    def grant(subject: "alice", scopes: Grant::SCOPES)
      Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => subject, "scope" => scopes.join(" ")))
    end

    def as(charter, analysis: nil)
      Current.grant = charter.grant(scopes: Feed::FILING_SCOPES, speaking_for: "alice")
      Current.acting_for = charter.id
      Current.analysis = analysis
      yield
    ensure
      Current.grant = nil
      Current.acting_for = nil
      Current.analysis = nil
    end
end
