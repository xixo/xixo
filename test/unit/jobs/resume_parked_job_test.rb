require "test_helper"
require_relative "../../support/machines"

class ResumeParkedJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Machines

  setup do
    @tenant = Tenant.create!(subdomain: "room-#{SecureRandom.hex(4)}", name: "Room")
    @machine = machine_on(@tenant)

    Tenant.switch(@tenant) do
      @machine.update_columns(details: @machine.details.deep_merge("machine" => reads("text")))
      @feed = Feed.create!(type: Feed::FILE, key: "notes.txt", title: "notes.txt")
    end
  end

  test "a full queue leaves parked work parked, and the job comes back for it by itself" do
    Tenant.switch(@tenant) do
      parked = Analysis.create!(feed: @feed, cause: "sync", status: Analysis::PARKED, waits_for: "text", waits_on: @machine)
      ResumeParkedJob::BATCH.times { Analysis.create!(feed: @feed, cause: "sync", status: "queued") }

      assert_no_enqueued_jobs(only: AnalyzeFeedJob) do
        assert_enqueued_with(job: ResumeParkedJob, args: [ nil ]) { ResumeParkedJob.perform_now }
      end
      assert_equal Analysis::PARKED, parked.reload.status

      assert_no_enqueued_jobs(only: ResumeParkedJob) { ResumeParkedJob.perform_now }
    end
  end

  test "a full queue with nothing parked schedules nothing" do
    Tenant.switch(@tenant) do
      ResumeParkedJob::BATCH.times { Analysis.create!(feed: @feed, cause: "sync", status: "queued") }

      assert_no_enqueued_jobs { ResumeParkedJob.perform_now }
    end
  end

  test "room left in the queue resumes that many parked analyses, oldest first" do
    Tenant.switch(@tenant) do
      (ResumeParkedJob::BATCH - 2).times { Analysis.create!(feed: @feed, cause: "sync", status: "queued") }
      parked = 3.times.map { Analysis.create!(feed: @feed, cause: "sync", status: Analysis::PARKED, waits_for: "text", waits_on: @machine) }

      assert_enqueued_with(job: ResumeParkedJob, args: [ nil ]) { ResumeParkedJob.perform_now }

      assert_equal %w[queued queued parked], parked.map { |analysis| analysis.reload.status }
    end
  end

  test "an upload resumes before files a sync found earlier" do
    Tenant.switch(@tenant) do
      (ResumeParkedJob::BATCH - 1).times { Analysis.create!(feed: @feed, cause: "sync", status: "queued") }
      synced, uploaded = %w[sync upload].map do |cause|
        Analysis.create!(feed: @feed, cause: cause, status: Analysis::PARKED, waits_for: "text", waits_on: @machine)
      end

      ResumeParkedJob.perform_now

      assert_equal %w[parked queued], [ synced, uploaded ].map { |analysis| analysis.reload.status }
    end
  end
end
