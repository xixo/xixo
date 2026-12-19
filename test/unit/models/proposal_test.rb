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

  test "an administrator makes any writable folder into a space, even on a laptop, and a read-only one is refused" do
    Tenant.switch(@tenant) do
      assert_equal [ "/srv/xixo" ], @media.reload.spaces
      assert @space.space?
      assert_not @desktop.space?
      assert_not @mac.reload.keeps?

      assert @desktop.space!(true, grant: grant).space?
      assert_equal [ "/Users/jon/Desktop" ], @mac.reload.spaces
      @desktop.space!(false, grant: grant)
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

        refused = Tool::Space.call(server_context: {}, do: "propose", id: @kept.id.to_s, into: "Finance/2026", reason: "Already home.")
        assert refused.error?
        assert_match(/already lives at Finance\/2026\/march.pdf/, refused.content.first[:text])

        inside = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @space.key).content.first[:text])
        assert_equal [ @kept.id.to_s ], inside["files"].map { |held| held["id"] }
        assert_nil inside["files"].first["twin"]
        assert_equal [], charter.schedule.reload.source_ids - [ @desktop.id.to_s ]

        filed = JSON.parse(Tool::Space.call(server_context: {}, do: "propose", id: @kept.id.to_s, into: "Finance",
                                            reason: "One folder for finance.").content.first[:text])
        assert_equal [ "proposed", "Finance", "a person approves it before it moves" ], filed.values_at("status", "into", "note")

        looked = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key).content.first[:text])
        assert_equal [], looked["files"]
      end

      held = Proposal.open.find_by!(feed: @shot)
      assert_equal [ @space.id, "Finance/2026/march.pdf" ], Proposal.open.find_by!(feed: @kept).values_at(:from_resource_id, :from_path)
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

  test "a proposal settles after its move, is declined after the folder stops being a space, and takes a file from the space's own machine" do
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
      @media.update!(details: @media.details.merge("machine" => @media.machine.merge("folders" => [ "/srv/xixo", "/srv/inbox" ], "writable" => [ "/srv/xixo", "/srv/inbox" ])))
      inside = Resource::Filesystem.create!(key: "media-inbox", details: { "folder" => "/srv/inbox" }, via: @media.reload)
      near = Reference.discover!(resource: inside, locator: { "path" => "near.png" }, locator_key: "near.png", mime: "image/png", title: "near.png").feed
      held = Proposal.propose!(space: @space, feed: near, into: "Inbox", reason: "Near.")
      assert_equal [ inside.id, "near.png", "Inbox" ], [ held.from_resource_id, held.from_path, held.into ]

      run = held.approve!(grant).run
      assert_equal [ inside.id ], run.selector["sources"]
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

  test "a move the model is sure of starts at once, up to the run's caps, and the rest wait for a person" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Everything from the Desktop.", speaks_for: "alice", moves_per_run: 2,
                               bytes_per_run: 1.megabyte)
      run = charter.analyses.create!(cause: "schedule", status: "running")
      desktop = @desktop
      small = (1..3).map do |n|
        Reference.discover!(resource: desktop, locator: { "path" => "note#{n}.txt", "size" => 100 }, locator_key: "note#{n}.txt",
                            mime: "text/plain", title: "note#{n}.txt").feed
      end
      big = Reference.discover!(resource: desktop, locator: { "path" => "film.mov", "size" => 2.megabytes }, locator_key: "film.mov",
                                mime: "video/quicktime", title: "film.mov").feed

      unsure = Reference.discover!(resource: desktop, locator: { "path" => "maybe.txt", "size" => 100 }, locator_key: "maybe.txt",
                                   mime: "text/plain", title: "maybe.txt").feed

      as(charter, analysis: run) do
        guessed = propose(unsure, "Notes")
        assert_equal [ "proposed", "a person approves it before it moves" ], guessed.values_at("status", "note")

        first = propose(small[0], "Notes", sure: true)
        assert_equal [ "moving", "it was sure, so the move started" ], first.values_at("status", "note")
        assert first["run"].present?

        heavy = propose(big, "Films", sure: true)
        assert_equal "proposed", heavy["status"]
        assert_match(/bytes, the organizer's cap/, heavy["note"])

        second = propose(small[1], "Notes", sure: true)
        assert_equal "moving", second["status"]

        third = propose(small[2], "Notes", sure: true)
        assert_equal "proposed", third["status"]
        assert_match(/moved its 2 files, the organizer's cap/, third["note"])
      end

      assert_equal [ "proposed", "moving", "proposed", "moving", "proposed" ], Proposal.order(:id).pluck(:status)
      assert_equal [ false, true, true, true, true ], Proposal.order(:id).pluck(:sure)
      assert_equal [ Proposal::CHARTER, Proposal::CHARTER ], Proposal.where(status: "moving").pluck(:decided_by)
      assert_equal 2, Run.where(kind: "move").count
      assert_equal [ 100, 100, 2.megabytes, 100, 100 ], Proposal.order(:id).pluck(:size)
    end
  end

  test "an organizer's prompt runs on the model server it names, else on the one analysis uses" do
    Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(key: "ollama-mac", name: "Ollama on mac",
                                         details: { "base_url" => "http://127.0.0.1:9", "models" => { "default" => "qwen3:8b" } })
      media = Resource::OpenaiCompatible.create!(key: "ollama-media", name: "Ollama on media",
                                                 details: { "base_url" => "http://127.0.0.1:9", "models" => { "default" => "qwen3:8b" } })
      charter = Feed.create!(type: Feed::ADDRESS, key: "/organize-media-xixo", title: "Organizer", space: @space)
      charter.create_schedule!(prompt: "Screenshots by month.", speaks_for: "alice", runs_on: media)
      assert_not charter.schedule.update(runs_on: @desktop)
      assert_match(/is not a model server/, charter.schedule.errors.full_messages.to_sentence)

      taken = []
      Agent.define_singleton_method(:new) do |**given|
        taken << given[:inference]
        Struct.new(:inference_key).new(nil)
      end
      run = charter.analyses.create!(cause: "schedule", status: "running")
      AnalyzeFeedJob.new(@tenant.id, charter.id, run.id).send(:considered, charter.reload)
      charter.schedule.reload.update!(runs_on: nil)
      AnalyzeFeedJob.new(@tenant.id, charter.id, run.id).send(:considered, charter.reload)

      assert_equal [ media, nil ], taken
    ensure
      Agent.singleton_class.remove_method(:new) if Agent.singleton_methods(false).include?(:new)
    end
  end

  test "an uploaded file is put to the charter once it has been read, and only then" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Screenshots from the Desktop.", speaks_for: "alice")
      charter.schedule.learned!(@desktop.id)

      feed = Feed.create!(type: Feed::FILE, key: "bill.png", title: "bill.png")
      analysis = Analysis.open!(feed: feed, cause: "upload")
      Reference.record!(feed: feed, resource: @desktop, locator_key: "bill.png", locator: { "path" => "bill.png" }, mime: "image/png")
      assert_empty Array(charter.schedule.reload.arrived)

      AnalyzeFeedJob.new(@tenant.id, feed.id, analysis.id).send(:file, feed)
      assert_equal [ feed.id.to_s ], charter.schedule.reload.arrived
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

  test "a space's layout places each move by the file's own date, from its metadata, else its modified time" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Screenshots go under Screenshots.", speaks_for: "alice", layout: "month")
      assert_not charter.schedule.update(layout: "weekly")

      @shot.analyses.create!(cause: "sync", status: "done", finished_at: Time.current,
                             steps: { "metadata" => { "result" => { "CreateDate" => "2025:05:19 12:05:54", "DateTimeOriginal" => "2025:04:01 08:00:00" } } })
      assert_equal "Screenshots/2025/04", Proposal.propose!(space: @space, feed: @shot, into: "Screenshots", reason: "A screenshot.").into

      dated = Reference.discover!(resource: @desktop, locator: { "path" => "old.txt", "modified_at" => "2019-07-04T10:00:00Z" }, locator_key: "old.txt",
                                  mime: "text/plain", title: "old.txt").feed
      assert_equal "2019/07", Proposal.propose!(space: @space, feed: dated, into: "", reason: "A note.").into

      undated = Reference.discover!(resource: @desktop, locator: { "path" => "new.txt" }, locator_key: "new.txt", mime: "text/plain", title: "new.txt").feed
      assert_equal "Notes/#{Time.current.strftime('%Y/%m')}", Proposal.propose!(space: @space, feed: undated, into: "Notes", reason: "A note.").into

      charter.schedule.update!(layout: "day")
      assert_equal "Finance/2019/07/04", Proposal.propose!(space: @space, feed: dated.tap { Proposal.where(feed: dated).delete_all }, into: "Finance", reason: "x").into
      charter.schedule.update!(layout: "")
      assert_equal "Finance", Proposal.propose!(space: @space, feed: dated.tap { Proposal.where(feed: dated).delete_all }, into: "Finance", reason: "x").into

      assert_nil Feed.time_told("not a date")
      assert_nil Feed.time_told(nil)
      as(charter) do
        charter.schedule.update!(layout: "year")
        looked = JSON.parse(Tool::Space.call(server_context: {}, do: "look").content.first[:text])
        assert_match(/laid out by year/, looked["layout"])
      end
    end
  end

  test "a file the space already holds byte for byte is a twin, and approving its proposal removes the copy outside" do
    Tenant.switch(@tenant) do
      charter = Feed.create!(type: Feed::ADDRESS, key: "/space-media-xixo", title: "Charter", space: @space)
      charter.create_schedule!(prompt: "Everything from the Desktop.", speaks_for: "alice", layout: "month")
      same = "a" * 64
      @kept.references.update_all(digest: same)
      copy = Reference.discover!(resource: @desktop, locator: { "path" => "march copy.pdf", "size" => 100 }, locator_key: "march copy.pdf",
                                 mime: "application/pdf", title: "march copy.pdf")
      copy.update_columns(digest: same)

      as(charter) do
        looked = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key).content.first[:text])
        twin, other = looked["files"].partition { |held| held["id"] == copy.feed_id.to_s }
        assert_equal "Finance/2026/march.pdf", twin.first["twin"]
        assert other.none? { |held| held.key?("twin") }

        proposed = propose(copy.feed, "Finance")
        assert_equal [ "remove", "Finance/2026/march.pdf", "proposed" ], proposed.values_at("kind", "twin", "status")
        assert_match(/already holds these bytes/, proposed["note"])
      end

      held = Proposal.open.sole
      assert_equal [ "remove", "", "Finance/2026/march.pdf", @desktop.id, "march copy.pdf" ],
                   [ held.kind, held.into, held.twin_path, held.from_resource_id, held.from_path ]

      asked = []
      held.from_resource.machine.define_singleton_method(:ask) do |verb, args = {}, within: nil|
        asked << [ verb, args ]
        { "removed" => true }
      end
      assert_no_enqueued_jobs(only: PlanMoveJob) { held.approve!(grant) }
      assert_equal [ [ "remove", { "folder" => "/Users/jon/Desktop", "path" => "march copy.pdf", "sha256" => same, "size" => 100, "prune" => false } ] ], asked
      assert_equal [ "done", "alice" ], [ held.reload.status, held.decided_by ]
      assert copy.reload.gone_at.present?
      assert_nil @kept.references.first.reload.gone_at

      other = Reference.discover!(resource: @desktop, locator: { "path" => "march again.pdf", "size" => 100 }, locator_key: "march again.pdf",
                                  mime: "application/pdf", title: "march again.pdf")
      other.update_columns(digest: same)
      again = Proposal.propose!(space: @space, feed: other.feed, into: "Finance", reason: "A twin.")
      assert again.twin?
      @kept.references.update_all(digest: "b" * 64)
      refused = assert_raises(Resource::Refused) { again.approve!(grant) }
      assert_match(/no longer holds the same bytes/, refused.message)
      assert_equal "proposed", again.reload.status
      assert_nil other.reload.gone_at

      @kept.references.update_all(digest: same)
      gone = Proposal.propose!(space: @space, feed: other.feed, into: "Finance", reason: "A twin.")
      gone.from_resource.machine.define_singleton_method(:ask) { |*| raise Resource::Offline, "mac: xixo link is not connected" }
      assert_match(/stays on mac-desktop: mac: xixo link is not connected/, assert_raises(Resource::Refused) { gone.approve!(grant) }.message)
      assert_equal "proposed", gone.reload.status
    end
  end

  test "a finished move goes back to the folder it came from for 30 days, and a twin's removal, an old move, or a file gone from the space do not" do
    Tenant.switch(@tenant) do
      moved = Proposal.propose!(space: @space, feed: @shot, into: "Screenshots", reason: "A screenshot.")
      assert_match(/only a finished move goes back/, assert_raises(Resource::Refused) { moved.undo!(grant) }.message)

      moved.update_columns(status: "done", decided_at: 2.days.ago, decided_by: "alice")
      @shot.references.update_all(resource_id: @space.id, locator_key: "Screenshots/Screenshot 2026-11-29.png")
      assert moved.reload.undoable?
      assert_in_delta 28.days.from_now, moved.undo_until, 60

      assert_enqueued_with(job: PlanMoveJob) { moved.undo!(grant) }
      assert_equal "returning", moved.status
      back = moved.undo_run
      assert_equal [ "move", @desktop.id, "", { "id" => [ @shot.id.to_s ] } ],
                   [ back.kind, back.resource_id, back.selector["into"], back.selector["feeds"] ]
      assert_not moved.undoable?

      Move.create!(run: back, source: @space, destination: @desktop, feed: @shot, path: "Screenshots/Screenshot 2026-11-29.png",
                   target: "Screenshot 2026-11-29.png", size: 10, status: "failed", error: "mac-desktop already holds another file at Screenshot 2026-11-29.png")
      back.update_columns(status: "done")
      assert_equal "done", moved.settle!.status
      assert_match(/already holds another file/, moved.undo_error)
      assert moved.undoable?

      Move.where(run: back).update_all(status: "done", error: nil)
      moved.update_columns(status: "returning", undo_error: nil)
      assert_equal "returned", moved.settle!.status
      assert moved.undone_at.present?
      assert_not moved.undoable?

      nested = Reference.discover!(resource: @desktop, locator: { "path" => "Papers/tax.pdf", "size" => 10 }, locator_key: "Papers/tax.pdf",
                                   mime: "application/pdf", title: "tax.pdf").feed
      filed = Proposal.propose!(space: @space, feed: nested, into: "Finance", reason: "Tax.")
      filed.update_columns(status: "done", decided_at: 40.days.ago)
      nested.references.update_all(resource_id: @space.id, locator_key: "Finance/tax.pdf")
      assert_not filed.undoable?
      assert_match(/more than 30 days ago/, assert_raises(Resource::Refused) { filed.undo!(grant) }.message)

      filed.update_columns(decided_at: 1.day.ago)
      filed.undo!(grant)
      assert_equal "Papers", filed.undo_run.selector["into"]

      gone = Proposal.propose!(space: @space, feed: @kept.tap { |feed| feed.references.update_all(resource_id: @desktop.id) }, into: "", reason: "x")
      gone.update_columns(status: "done", decided_at: 1.day.ago)
      assert_match(/no longer lives in/, assert_raises(Resource::Refused) { gone.undo!(grant) }.message)

      twin = Proposal.new(space: @space, feed: @shot, kind: Proposal::REMOVE, status: "done", decided_at: 1.hour.ago, reason: "x",
                          from_resource: @desktop, from_path: "copy.png", twin_path: "Screenshots/Screenshot 2026-11-29.png")
      twin.save!(validate: false)
      assert_not twin.undoable?
    end
  end

  test "a file in a read-only folder is copied in, look leaves it out once copied, and undoing removes only the copy" do
    Tenant.switch(@tenant) do
      held = Resource::Machine.find(@mac.id)
      held.update!(details: held.details.merge("machine" => held.machine.merge("writable" => [])))
      @desktop.reload
      charter = Feed.create!(type: Feed::ADDRESS, key: "/organize-media-xixo", title: "Organizer", space: @space)
      charter.create_schedule!(prompt: "Copy in screenshots.", speaks_for: "alice")
      copied = nil

      as(charter) do
        looked = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key).content.first[:text])
        assert_equal "#{@desktop.key} is read only, so its files are copied and the originals stay", looked["copies"]
        assert_equal [ @shot.id.to_s ], looked["files"].map { |file| file["id"] }
        assert_equal [ @desktop.key ], JSON.parse(Tool::Space.call(server_context: {}, do: "look").content.first[:text])["draws_from"]

        proposed = propose(@shot, "Screenshots")
        assert_equal [ "copy", "proposed" ], proposed.values_at("kind", "status")
        assert_match(/read only, so the file is copied/, proposed["note"])

        copied = Proposal.open.find_by!(feed: @shot)
        started = copied.approve!(grant).run
        assert_equal [ true, [ @desktop.id ] ], started.selector.values_at("keep", "sources")

        Reference.record!(feed: @shot, resource: @space, locator: { "path" => "Screenshots/Screenshot 2026-11-29.png", "size" => 10 },
                          locator_key: "Screenshots/Screenshot 2026-11-29.png").update_columns(digest: "a" * 64)
        Move.create!(run: started, source: @desktop, destination: @space, feed: @shot, path: "Screenshot 2026-11-29.png",
                     target: "Screenshots/Screenshot 2026-11-29.png", size: 10, sha256: "a" * 64, status: "done")
        started.update_columns(status: "done")
        assert_equal "done", copied.settle!.status

        again = JSON.parse(Tool::Space.call(server_context: {}, do: "look", folder: @desktop.key).content.first[:text])
        assert_equal [], again["files"]
        refused = Tool::Space.call(server_context: {}, do: "propose", id: @shot.id.to_s, into: "Elsewhere", reason: "Again.")
        assert refused.error?
        assert_match(%r{already has a copy at Screenshots/Screenshot 2026-11-29.png}, refused.content.first[:text])
      end

      copied.update_columns(decided_at: 1.day.ago)
      assert copied.reload.undoable?
      removed = []
      copied.space.define_singleton_method(:removed!) { |path, **told| removed << [ path, told ] }
      copied.undo!(grant)

      assert_equal [ [ "Screenshots/Screenshot 2026-11-29.png", { sha256: "a" * 64, size: 10, prune: true } ] ], removed
      assert_equal "returned", copied.status
      live = @shot.references.originals.where(gone_at: nil).pluck(:resource_id, :locator_key)
      assert_equal [ [ @desktop.id, "Screenshot 2026-11-29.png" ] ], live
    end
  end

  private

    def propose(feed, into, sure: false)
      JSON.parse(Tool::Space.call(server_context: {}, do: "propose", id: feed.id.to_s, into: into, reason: "It belongs there.",
                                  sure: sure).content.first[:text])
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
