require "test_helper"

class AnalyzeFeedJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "run-#{SecureRandom.hex(4)}", name: "Analysis runs")

    Tenant.switch(@tenant) do
      @storage = Resource::Database.create!(key: "drop", name: "Drop")
      @storage.upload("notes.txt", "remember the milk")

      @feed = Feed.create!(type: Feed::FILE, key: "notes.txt", title: "notes.txt")
      Reference.record!(feed: @feed, resource: @storage,
                        locator_key: "notes.txt", locator: { "key" => "notes.txt" })
    end
  end

  test "a pass files the feed under its content type, as a feed of its own" do
    Tenant.switch(@tenant) { @feed.analyze! }

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      assert_equal [ "text/plain" ], @feed.reload.mimes.map(&:key)
      assert_equal 1, Feed.mimes.where(key: "text/plain").count
      assert_empty @feed.tags
    end
  end

  test "a run someone asked for is enqueued ahead of a sync's bulk" do
    Tenant.switch(@tenant) do
      @feed.analyze!(cause: "manual")
      @feed.analyze!(cause: "sync")
    end

    priorities = enqueued_jobs.select { |job| job["job_class"] == "AnalyzeFeedJob" }.map { |job| job["priority"] }

    assert_equal Analysis::ASKED_PRIORITY, priorities.first
    assert_operator priorities.last, :>=, Lane::FIRST
  end

  test "roles served by one model share a lane, and another model gets a lane of its own" do
    Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(
        key: "local", details: { "base_url" => "https://inference.example.test/v1",
                                 "models" => { "agent" => "tools", "fast" => "small", "vision" => "small",
                                               "smart" => "large" } }
      )

      assert_equal Lane.priority(:fast), Lane.priority(:vision)
      assert_equal 3, [ Lane.priority(:fast), Lane.priority(:smart), Lane.priority(:agent) ].uniq.size
      assert_operator Lane.priority(:smart), :>=, Lane::FIRST
      assert_operator Lane.priority(:agent), :>, [ Lane.priority(:fast), Lane.priority(:smart) ].max
    end
  end

  test "a run someone waits on has a queue and a concurrency slot of its own, apart from bulk analysis" do
    Tenant.switch(@tenant) do
      @feed.analyze!(cause: "manual")
      @feed.analyze!(cause: "sync")
    end

    waited, bulk = enqueued_jobs.select { |job| job["job_class"] == "AnalyzeFeedJob" }
    assert_equal AnalyzeFeedJob::ASKED, waited["queue_name"]
    assert_equal "analysis", bulk["queue_name"]

    keys = [ waited, bulk ].map { |job| AnalyzeFeedJob.new(*job["arguments"]).concurrency_key }
    assert_equal [ "asked/#{@tenant.id}", "analysis/#{@tenant.id}" ], keys.map { |key| key.split("/").last(2).join("/") }

    clear_enqueued_jobs
    Tenant.switch(@tenant) { @feed.analyze!(cause: "manual") }
    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) { assert_equal "done", @feed.reload.analysis.status }
  end

  test "a model the agent shares with reading keeps one lane, and it is the last" do
    Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(
        key: "local", details: { "base_url" => "https://inference.example.test/v1",
                                 "models" => { "agent" => "large", "smart" => "large", "vision" => "small" } }
      )

      assert_equal Lane.priority(:agent), Lane.priority(:smart)
      assert_operator Lane.priority(:agent), :>, Lane.priority(:vision)
    end
  end

  test "a synced file is read and filed in one pass, with no agent" do
    analysis = Tenant.switch(@tenant) { @feed.analyze!(cause: "sync") }

    reading = enqueued_jobs.find { |job| job["job_class"] == "AnalyzeFeedJob" }
    assert_equal AnalyzeFeedJob::READING, reading["arguments"].last
    clear_enqueued_jobs

    Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(*reading["arguments"]) }

    assert_empty enqueued_jobs.select { |job| job["job_class"] == "AnalyzeFeedJob" }
    Tenant.switch(@tenant) do
      assert_equal "done", analysis.reload.status
      assert analysis.steps.key?("text")
      assert_nil analysis.steps["answer"]
      assert_equal [ "text/plain" ], @feed.reload.mimes.map(&:key)
    end
  end

  test "a staged upload is stored and read, then handed to the agent's lane to be tagged" do
    analysis = Tenant.switch(@tenant) do
      staged = Feed.create!(type: Feed::FILE, key: "plan.txt", title: "plan.txt")
      Staged.stage!(staged, path: "plan.txt", body: "a plan", mime: "text/plain")
      Analysis.create!(feed: staged, cause: "upload", status: "failed")
      staged.analyze!(cause: "sync")
    end

    reading = enqueued_jobs.find { |job| job["job_class"] == "AnalyzeFeedJob" }
    clear_enqueued_jobs
    Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(*reading["arguments"]) }

    filing = enqueued_jobs.find { |job| job["job_class"] == "AnalyzeFeedJob" }
    assert_equal AnalyzeFeedJob::FILING, filing["arguments"].last
    Tenant.switch(@tenant) do
      assert_equal "queued", analysis.reload.status
      assert_not analysis.feed.reload.staged?
      assert_equal "a plan", analysis.feed.reference.download.read
    end
  end

  test "an upload whose summary gave tags is filed under them in one pass, with no agent" do
    analysis = Tenant.switch(@tenant) do
      staged = Feed.create!(type: Feed::FILE, key: "roof.txt", title: "roof.txt")
      Staged.stage!(staged, path: "roof.txt", body: "a quote for the roof", mime: "text/plain")
      staged.analyze!(cause: "upload")
    end
    read = Object.new
    read.define_singleton_method(:extract!) { nil }
    read.define_singleton_method(:close!) { nil }
    read.define_singleton_method(:waiting) { nil }
    original = Analyzer.method(:for)
    Analyzer.define_singleton_method(:for) { |_feed, analysis: nil| read.tap { |held| held.define_singleton_method(:held) { analysis } } }
    read.define_singleton_method(:run) do
      now = Time.current.iso8601(3)
      held.write_step!("summary", { "started_at" => now, "finished_at" => now,
                                    "result" => { "summary" => "A quote.", "tags" => [ "Roof repair" ] } })
    end
    considered = false
    agent = Agent.method(:new)
    Agent.define_singleton_method(:new) { |*given, **named| considered = true; agent.call(*given, **named) }

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    assert_not considered
    Tenant.switch(@tenant) do
      assert_equal "done", analysis.reload.status
      assert_equal [ "Roof repair" ], analysis.feed.reload.tags.map(&:key)
      assert_not analysis.feed.staged?
    end
  ensure
    Analyzer.define_singleton_method(:for, original) if original
    Agent.singleton_class.remove_method(:new) if agent
  end

  test "an upload is stored even when its analysis fails" do
    analysis = Tenant.switch(@tenant) do
      staged = Feed.create!(type: Feed::FILE, key: "plan.txt", title: "plan.txt")
      Staged.stage!(staged, path: "plan.txt", body: "a plan", mime: "text/plain")
      staged.analyze!(cause: "upload")
    end
    broken = Object.new
    broken.define_singleton_method(:extract!) { raise Analyzer::Failed, "the model answered 500" }
    broken.define_singleton_method(:close!) { nil }
    original = Analyzer.method(:for)
    Analyzer.define_singleton_method(:for) { |*, **| broken }

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      assert_equal "failed", analysis.reload.status
      assert_not analysis.feed.reload.staged?
      assert_equal "a plan", analysis.feed.reference.download.read
    end
  ensure
    Analyzer.define_singleton_method(:for, original) if original
  end

  test "an upload with nowhere to go is still read, and stays staged" do
    analysis = Tenant.switch(@tenant) do
      staged = Feed.create!(type: Feed::FILE, key: "plan.txt", title: "plan.txt")
      Staged.stage!(staged, path: "plan.txt", body: "a plan", mime: "text/plain")
      @storage.update!(archived_at: Time.current)
      staged.analyze!(cause: "upload")
    end

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      assert_equal "done", analysis.reload.status
      assert_equal "a plan", analysis.step_result("text")
      assert analysis.feed.reload.staged?
    end
  end

  test "a read whose analysis was cancelled hands nothing on" do
    analysis = Tenant.switch(@tenant) { @feed.analyze!(cause: "sync") }
    reading = enqueued_jobs.find { |job| job["job_class"] == "AnalyzeFeedJob" }
    clear_enqueued_jobs

    Tenant.switch(@tenant) { analysis.cancel! }
    Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(*reading["arguments"]) }

    assert_empty enqueued_jobs.select { |job| job["job_class"] == "AnalyzeFeedJob" }
    Tenant.switch(@tenant) { assert_equal "cancelled", analysis.reload.status }
  end

  test "an address has no bytes to read, so its pass goes straight to the agent" do
    analysis = Tenant.switch(@tenant) do
      Feed.create!(type: Feed::ADDRESS, key: "/buy").tap { |feed| feed.create_schedule!(prompt: "find things") }.analyze!
    end

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      assert_equal "done", analysis.reload.status
      assert_empty analysis.steps
    end
  end

  test "an address is told the web search it can use, and how to keep what it finds" do
    Tenant.switch(@tenant) do
      Resource::Search.create!(key: "exa", details: { "provider" => "exa" }, credentials: { "api_key" => "k" })
      feed = Feed.create!(type: Feed::ADDRESS, key: "/buy")
      feed.create_schedule!(prompt: "find cool things to buy")

      prompt = AnalyzeFeedJob.new.send(:asked, feed)

      assert_match(/find cool things to buy/, prompt)
      assert_match(/key\s+"exa"/, prompt)
      assert_match(/connect the note to feed #{feed.id}/, prompt)
    end
  end

  test "asking for an analysis opens one before the job is enqueued" do
    analysis = nil

    assert_enqueued_with(job: AnalyzeFeedJob) do
      Tenant.switch(@tenant) { analysis = @feed.analyze! }
    end

    Tenant.switch(@tenant) do
      assert_equal "manual", analysis.cause
      assert_equal "queued", analysis.status
      assert_equal @feed, analysis.feed
    end
  end

  test "the analysis finishes when the pass does, and the feed is read" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      finished = analysis.reload

      assert_equal "done", finished.status
      assert finished.finished_at.present?
      assert finished.steps.key?("text")
      assert @feed.reload.analyzed_at.present?
    end
  end

  test "the job carries its analysis rather than opening a second one" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    enqueued = enqueued_jobs.find { |job| job["job_class"] == "AnalyzeFeedJob" }

    assert_equal [ @tenant.id, @feed.id, analysis.id, AnalyzeFeedJob::ASKED ], enqueued["arguments"]
  end

  test "a feed its analysis has read can still be destroyed" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    perform_enqueued_jobs(only: AnalyzeFeedJob)

    Tenant.switch(@tenant) do
      assert analysis.reload.reference_id.present?
      assert_nothing_raised { @feed.reload.destroy! }
      assert_equal 0, Analysis.count
    end
  end

  test "an analysis whose feed has gone away goes with it rather than being left open" do
    Tenant.switch(@tenant) { @feed.analyze! }
    Tenant.switch(@tenant) { @feed.destroy! }

    assert_nothing_raised { perform_enqueued_jobs(only: AnalyzeFeedJob) }

    Tenant.switch(@tenant) { assert_equal 0, Analysis.count }
  end

  test "bytes that may come back leave the analysis open while the job retries" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    Tenant.switch(@tenant) { ResourceBlob.find_by!(key: "notes.txt").destroy! }

    assert_enqueued_with(job: AnalyzeFeedJob) do
      Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(@tenant.id, @feed.id, analysis.id) }
    end

    Tenant.switch(@tenant) { assert analysis.reload.open?, "an analysis being retried is not finished" }
  end

  test "giving up on a feed closes its analysis with the reason" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    Tenant.switch(@tenant) do
      job = AnalyzeFeedJob.new(@tenant.id, @feed.id, analysis.id)
      job.fail_analysis(Resource::Failed.new("drop: no blob at notes.txt"))
    end

    Tenant.switch(@tenant) do
      failed = analysis.reload

      assert_equal "failed", failed.status
      assert_match(/no blob at notes.txt/, failed.error)
      assert failed.finished_at.present?
    end
  end

  test "an analysis marked running survives the pass that raised under it" do
    analysis = Tenant.switch(@tenant) { @feed.analyze! }

    Tenant.switch(@tenant) { ResourceBlob.find_by!(key: "notes.txt").destroy! }

    Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(@tenant.id, @feed.id, analysis.id) }

    Tenant.switch(@tenant) do
      assert_equal "running", analysis.reload.status,
                   "Tenant.switch is a savepoint; marking it running must not roll back with the read"
      assert_nil @feed.reload.analyzed_at
    end
  end

  test "a job given no analysis opens one rather than reading into nowhere" do
    Tenant.switch(@tenant) { AnalyzeFeedJob.perform_now(@tenant.id, @feed.id) }

    Tenant.switch(@tenant) do
      assert @feed.reload.analyzed_at.present?
      assert_equal 1, Analysis.count
      assert_equal "done", Analysis.last.status
    end
  end
end
