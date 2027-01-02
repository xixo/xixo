require "test_helper"
require_relative "../../support/machines"
require_relative "../../support/problems"

class CollectProblemsJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Machines
  include Problems

  setup do
    @tenant = Tenant.create!(subdomain: "kept-#{SecureRandom.hex(4)}", name: "Kept")
    @other = Tenant.create!(subdomain: "other-#{SecureRandom.hex(4)}", name: "Other")
  end

  test "reports become problems of their tenant, counted, and leave the disk" do
    with_problems do |dir|
      2.times { caught_in(@tenant) }
      assert_enqueued_with(job: ExplainProblemJob) { CollectProblemsJob.perform_now }
      caught_in(@tenant)
      CollectProblemsJob.perform_now

      held = inside { Problem.all.to_a }
      assert_equal [ [ "error", "RuntimeError", 3 ] ], held.map { |problem| [ problem.kind, problem.error_class, problem.times ] }
      assert_match(/\ARuntimeError/, held.first.headline)
      assert_empty Tenant.switch(@other) { Problem.all.to_a }
      assert_empty dir.glob("**/*.json")
    end
  end

  test "reports wait on disk while the database refuses them" do
    with_problems do |dir|
      caught_in(@tenant)
      refuse = ->(*) { raise ActiveRecord::ConnectionNotEstablished, "down" }
      with_singleton(Problem, :caught!, refuse) { assert_raises(ActiveRecord::ConnectionNotEstablished) { CollectProblemsJob.perform_now } }
      assert_equal 1, dir.glob("taken/*.json").size

      CollectProblemsJob.perform_now
      assert_equal 1, inside { Problem.count }
      assert_empty dir.glob("**/*.json")
    end
  end

  test "a quiet problem closes after a day, opens when the error is back, and goes after a month" do
    with_problems do
      caught_in(@tenant)
      CollectProblemsJob.perform_now
      inside { Problem.update_all(last_at: 25.hours.ago, updated_at: 25.hours.ago) }
      CollectProblemsJob.perform_now
      assert_equal 1, inside { Problem.closed.count }

      caught_in(@tenant)
      CollectProblemsJob.perform_now
      assert_equal 1, inside { Problem.open.count }

      inside { Problem.update_all(closed_at: 31.days.ago) }
      CollectProblemsJob.perform_now
      assert_equal 0, inside { Problem.count }
    end
  end

  test "a model explains a problem once, from the report and the code around it" do
    asked = nil
    model = Object.new
    model.define_singleton_method(:model_for) { |_role| "small" }
    model.define_singleton_method(:summarize) do |prompt, role:, schema:|
      asked = prompt
      { "title" => "A file could not be kept", "cause" => "It held a zero byte.", "advice" => "Report it." }
    end
    problem = inside { Problem.caught!(held("place" => "app/models/problem.rb:3:in 'Problem.x'")) }

    with_singleton(Resource, :for_role, ->(*) { model }) { inside { ExplainProblemJob.perform_now(problem.id) } }

    inside { problem.reload }
    assert_equal [ "A file could not be kept", "small", 1 ], [ problem.headline, problem.explained_by, problem.explain_tries ]
    assert_includes asked, "include TenantScoped"
    assert_empty inside { Problem.unexplained.to_a }
  end

  test "a place outside xixo's own code reads no file" do
    problem = inside { Problem.caught!(held("place" => "app/../config/master.rb:1:in 'x'")) }
    inside { assert_not_includes Problem::Explanation.new(problem).prompt, "Code:" }
  end

  test "a model that does not answer is asked three times, and the problem still shows" do
    problem = inside { Problem.caught!(held) }
    with_singleton(Resource, :for_role, ->(*) { raise Resource::Failed, "away" }) do
      4.times do
        inside { ExplainProblemJob.perform_now(problem.id) }
        inside { Problem.update_all(explain_tried_at: 1.hour.ago) }
      end
    end

    assert_equal Problem::MOST_TRIES, inside { problem.reload.explain_tries }
    assert_equal "RuntimeError in Thing#go", problem.headline
  end

  test "a check opens a problem, keeps one row while it fails, and closes it once it passes" do
    found = { "check:x" => { title: "Stuck", cause: "c", advice: "a" } }
    inside do
      2.times { Problem.checked!(found) }
      assert_equal [ [ "Stuck", 1, true ] ], Problem.all.map { |held| [ held.headline, held.times, held.open? ] }

      Problem.checked!({})
      assert_equal 0, Problem.open.count

      Problem.checked!(found)
      assert_equal [ 2 ], Problem.open.pluck(:times)
    end
  end

  test "analysis that stands still for thirty minutes is found, and one that finishes files is not" do
    inside do
      feed = Feed.create!(type: Feed::FILE, key: "a.txt", title: "a.txt")
      Analysis.create!(feed: feed, cause: "sync", status: "running", started_at: 1.hour.ago)
      job = SolidQueue::Job.create!(queue_name: "analysis", class_name: "AnalyzeFeedJob", arguments: {},
                                    concurrency_key: "AnalyzeFeedJob/analysis/#{@tenant.id}", scheduled_at: 40.minutes.ago)
      assert_match(/1 file is in line. 1 file is being read now/, watched["check:analysis"][:cause])

      Analysis.create!(feed: feed, cause: "sync", status: "done", finished_at: 5.minutes.ago)
      assert_nil watched["check:analysis"]

      Analysis.settled.update_all(finished_at: 1.hour.ago)
      job.update!(scheduled_at: 1.minute.ago)
      assert_nil watched["check:analysis"]
    ensure
      job&.destroy
    end
  end

  test "a connected machine that let two releases pass for a day is found" do
    machine = machine_on(@tenant)
    inside do
      machine.update_columns(created_at: 1.week.ago)
      with_singleton(Resource::Machine, :active, -> { Resource::Machine.where(id: machine.id) }) do
        stale = ->(*) { true }
        Resource::Machine.class_eval { alias_method :wants_before, :wants_update?; define_method(:wants_update?, &stale) }
        LinkRollout.create!(release: "a", phase: "first", started_at: 2.days.ago, phase_at: 2.days.ago)
        assert_empty watched.keys.grep(/updates/)
        LinkRollout.create!(release: "b", phase: "first", started_at: 1.hour.ago, phase_at: 1.hour.ago)
        assert_match(/has not taken the last 2 releases/, watched["check:updates:#{machine.id}"][:cause])
      ensure
        Resource::Machine.class_eval { alias_method :wants_update?, :wants_before; remove_method :wants_before }
      end
    end
  end

  test "object storage whose CORS rules keep this xixo's browsers out is a problem, and the storage stays up" do
    ENV["XIXO_PUBLIC_ORIGIN"] = "https://%{subdomain}.xixo.example"

    inside do
      key = "cors-#{SecureRandom.hex(4)}"
      FakeS3.store.create_bucket(bucket: key)
      store = Resource::S3.create!(key: key, name: "Files", details: { "endpoint" => FakeS3::ENDPOINT, "direct" => true },
                                   credentials: { "access_key_id" => "k", "secret_access_key" => "s" })

      assert_not watched.key?("check:cors:#{store.id}")

      store.update!(details: store.details.merge("prefix" => "files/"))
      FakeS3.store.allow_only(key, "https://elsewhere.example")

      found = watched.fetch("check:cors:#{store.id}")

      assert_equal "A browser cannot send files to Files", found[:title]
      assert_match(/PUT from https:\/\/#{@tenant.subdomain}.xixo.example/, found[:cause])

      store.probe

      assert_not store.reload.down?
    end
  ensure
    ENV["XIXO_PUBLIC_ORIGIN"] = nil
  end

  private

    def inside(&) = Tenant.switch(@tenant, &)
    def watched = Problem::Watch.new.call

    def caught_in(tenant)
      Tenant.switch(tenant) { raise "went wrong" }
    rescue RuntimeError => e
      Rails.error.report(e, handled: false)
    end

    def held(changes = {})
      now = Time.current.utc.iso8601(3)
      { "signature" => "s", "error_class" => "RuntimeError", "message" => "m", "place" => "app/x.rb:1:in 'Thing#go'",
        "times" => 1, "first_at" => now, "last_at" => now }.merge(changes)
    end

    def with_singleton(target, name, body)
      before = target.method(name)
      target.define_singleton_method(name, &body)
      yield
    ensure
      target.define_singleton_method(name, before)
    end
end
