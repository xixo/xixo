require "test_helper"

class MeasureCountTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "counted-#{SecureRandom.hex(4)}", name: "Counted")
    @hour = 1.hour.ago.utc.beginning_of_hour
  end

  test "the last full hour is counted once, whatever the number of runs" do
    inside do
      feed = Feed.create!(type: Feed::FILE, key: "a.txt", title: "a.txt")
      done(feed, 10, turns: [ { "model" => "small", "ms" => 1500 }, { "model" => "small", "ms" => 500, "error" => "away" } ])
      done(feed, 30, status: "failed")
      Analysis.create!(feed: feed, cause: "sync", status: "done", started_at: Time.current, finished_at: Time.current.end_of_hour)
      Analysis.create!(feed: feed, cause: "sync", status: "queued")

      2.times { Measure::Count.new.call }
      held = Measure.where(hour: @hour).to_h { |measure| [ [ measure.name, measure.label ].compact_blank.join(" "), measure.value ] }

      assert_equal({ "finished" => 1.0, "failed" => 1.0, "repeated" => 1.0, "typical_seconds" => 20.0, "slowest_seconds" => 30.0,
                     "queued" => 1.0, "running" => 0.0, "waiting" => 0.0,
                     "model_calls small" => 2.0, "model_failures small" => 1.0, "model_seconds small" => 2.0 },
                   held.except("queue_wait_seconds"))
    end
  end

  test "hours missed while the server was down are counted, up to two days back" do
    inside do
      Measure::Count.new.call
      assert_equal 48, Measure.where(name: "finished").count
      Measure.where(hour: 3.hours.ago..).delete_all
      Measure::Count.new.call
      assert_equal 48, Measure.where(name: "finished").count
    end
  end

  test "measures go after thirteen months" do
    inside do
      Measure.create!(name: "finished", hour: 14.months.ago, value: 1)
      Measure.create!(name: "finished", hour: 12.months.ago, value: 1)
    end
    CountMeasuresJob.perform_now
    inside { assert_equal 1, Measure.where(hour: ...3.days.ago).count }
  end

  private

    def inside(&) = Tenant.switch(@tenant, &)

    def done(feed, seconds, status: "done", turns: [])
      Analysis.create!(feed: feed, cause: "sync", status: status, started_at: @hour + 1.minute, finished_at: @hour + 1.minute + seconds, turns: turns)
    end
end
