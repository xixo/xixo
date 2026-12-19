require "test_helper"

class SummarizeUnsummarizedJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @tenant = Tenant.create!(subdomain: "unsum-#{SecureRandom.hex(4)}", name: "Unsummarized")
  end

  def analyzed(feed, summary: nil)
    analysis = Analysis.open!(feed: feed, cause: "sync")
    analysis.write_step!("summary", { "result" => { "summary" => summary } }) if summary
    analysis.finished!
    feed.references.each { |held| held.update_columns(analyzed_at: Time.current) }
    feed
  end

  def inference!
    Resource::OpenaiCompatible.create!(
      key: "ollama", details: { "base_url" => "http://127.0.0.1:1", "models" => { "smart" => "qwen3:8b" } }
    )
  end

  test "a file analyzed before there was a model is analyzed again once one arrives" do
    Tenant.switch(@tenant) do
      missed = analyzed(create_feed(key: "GIG_2125.NEF", locator_key: "GIG_2125.NEF"))
      told = analyzed(create_feed(key: "dentist.ics", locator_key: "dentist.ics"), summary: "A cleaning.")
      pending = create_feed(key: "new.txt", locator_key: "new.txt")

      assert_equal [ missed.id ], Feed.unsummarized.pluck(:id)
      assert_not_includes Feed.unsummarized, told
      assert_not_includes Feed.unsummarized, pending

      assert_enqueued_jobs 1, only: SummarizeUnsummarizedJob do
        inference!
      end

      assert_enqueued_jobs 1, only: AnalyzeFeedJob do
        SummarizeUnsummarizedJob.perform_now
      end

      assert_empty Feed.unsummarized, "a file already being analyzed again is not queued twice"
    end
  end

  test "a file that finished with nothing to summarize while a model answered is left alone" do
    Tenant.switch(@tenant) do
      inference!
      travel 1.minute
      analyzed(create_feed(key: "arrow.svg", locator_key: "arrow.svg"))

      assert_no_enqueued_jobs(only: AnalyzeFeedJob) { SummarizeUnsummarizedJob.perform_now }
    end
  end

  test "a file whose summary failed is tried again after a week" do
    Tenant.switch(@tenant) do
      inference!
      travel 1.minute
      failed = create_feed(key: "lease.pdf", locator_key: "lease.pdf")
      analyzed(failed)
      failed.analyses.sole.update_columns(status: "failed", error: "Failed to load model")

      assert_no_enqueued_jobs(only: AnalyzeFeedJob) { SummarizeUnsummarizedJob.perform_now }

      travel Feed::SUMMARY_TRIED_EVERY + 1.minute

      assert_enqueued_jobs(1, only: AnalyzeFeedJob) { SummarizeUnsummarizedJob.perform_now }
    end
  end

  test "a long backlog goes in a batch at a time, and leaves the queue short" do
    Tenant.switch(@tenant) do
      (SummarizeUnsummarizedJob::BATCH + 3).times { |n| analyzed(create_feed(key: "#{n}.txt", locator_key: "#{n}.txt")) }
      inference!

      assert_enqueued_with(job: SummarizeUnsummarizedJob) { SummarizeUnsummarizedJob.perform_now }
      assert_equal SummarizeUnsummarizedJob::BATCH, Analysis.where(status: "queued").count

      SummarizeUnsummarizedJob.perform_now

      assert_equal SummarizeUnsummarizedJob::BATCH, Analysis.where(status: "queued").count
    end
  end

  test "nothing is queued while no model server answers" do
    Tenant.switch(@tenant) do
      analyzed(create_feed(key: "note.txt", locator_key: "note.txt"))

      assert_no_enqueued_jobs(only: AnalyzeFeedJob) { SummarizeUnsummarizedJob.perform_now }
    end
  end

  test "the hourly sweep starts outside any tenant and reaches each one" do
    Current.tenant = nil

    assert_enqueued_with(job: SummarizeUnsummarizedJob) { SweepUnsummarizedJob.perform_later && perform_enqueued_jobs(only: SweepUnsummarizedJob) }
  end

  test "every job the schedule names runs across tenants" do
    named = YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).fetch("shared").values.filter_map { |held| held["class"] }

    assert_empty named.reject { |job| job.constantize.across_tenants }
  end

  test "reading one of two identical copies counts for both, so a sync does not read the file again" do
    Tenant.switch(@tenant) do
      feed = create_feed(key: "arrow.svg", locator_key: "a/arrow.svg")
      first = feed.references.sole
      first.update!(digest: "same")
      copy = feed.references.create!(resource: scratch_resource, locator_key: "b/arrow.svg", locator: {}, digest: "same")
      other = feed.references.create!(resource: scratch_resource, locator_key: "c/arrow.svg", locator: {}, digest: "different")

      first.analyzed!

      assert_not copy.reload.awaiting_analysis?
      assert_predicate other.reload, :awaiting_analysis?
    end
  end

  test "a model resource that only checks in does not reanalyze anything" do
    Tenant.switch(@tenant) do
      held = inference!

      assert_no_enqueued_jobs only: SummarizeUnsummarizedJob do
        held.update!(checked_at: Time.current)
      end
    end
  end
end
