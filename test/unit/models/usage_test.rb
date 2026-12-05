require "test_helper"

class UsageTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "usage-#{SecureRandom.hex(4)}", name: "Usage")
  end

  test "a tally adds up within a day, across days, and only inside a tenant" do
    Tenant.switch(@tenant) do
      Tally.add("searches")
      Tally.add("searches", 2)
      Tally.add("searches", 5, on: 20.days.ago.to_date)
      Tally.add("searches_empty", 0)

      assert_equal 3, Tally.counted("searches", since: 7.days.ago)
      assert_equal 8, Tally.counted("searches", since: 30.days.ago)
      assert_equal 0, Tally.counted("searches_empty", since: 30.days.ago)
      assert_equal 2, Tally.count
      assert_raises(ArgumentError) { Tally.add("clicks") }
    end

    Current.reset
    assert_nil Tally.add("searches")
  end

  test "usage counts questions by how they ended, searches, agent calls, additions, and what waits" do
    Tenant.switch(@tenant) do
      note = Feed.create!(type: Feed::NOTE, key: "asked", title: "Asked")
      file = Feed.create!(type: Feed::FILE, key: "doc.pdf", title: "doc.pdf")

      asked(note, "answered", seconds: 10, ago: 1.day)
      asked(note, "answered", seconds: 40, ago: 2.days)
      asked(note, "world", seconds: 20, ago: 3.days)
      Analysis.create!(feed: note, cause: "ask", status: "failed", question: "x", created_at: 4.days.ago)
      asked(note, "answered", seconds: 90, ago: 20.days)
      Analysis.create!(feed: file, cause: "sync", status: "parked", updated_at: 5.days.ago)
      Analysis.create!(feed: file, cause: "sync", status: "parked", updated_at: 1.day.ago)

      Tally.add("searches", 12)
      Tally.add("searches_empty", 3)
      Tally.add("searches", 7, on: 20.days.ago.to_date)

      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "ada", "scope" => Grant::SIGN_IN.join(" ")))
      AuditEvent.record(channel: "mcp", action: "search", status: "ok", grant: grant, duration_ms: 300)
      AuditEvent.record(channel: "mcp", action: "search", status: "ok", grant: grant, duration_ms: 31_000)
      AuditEvent.record(channel: "mcp", action: "feed", status: "denied", grant: grant, duration_ms: 5)
      AuditEvent.record(channel: "mcp", action: "feed", status: "error", grant: grant, duration_ms: 8)
      AuditEvent.record(channel: "graphql", action: "set_machine_plan", status: "ok", grant: grant)

      week = Usage.new(days: 7)
      assert_equal [ 4, 2, 1, 1 ], [ week.asks, week.asks_from_catalog, week.asks_elsewhere, week.asks_failed ]
      assert_equal 20.0, week.answer_seconds_median
      assert_equal 40.0, week.answer_seconds_slowest
      assert_equal [ 12, 3 ], [ week.searches, week.searches_empty ]
      assert_equal [ 4, 1, 1, 154, 31_000 ], [ week.tool_calls, week.tool_calls_refused, week.tool_calls_failed, week.tool_median_ms, week.tool_slowest_ms ]
      assert_equal 2, week.added
      assert_equal 2, week.parked
      assert_in_delta 5.days.ago, week.parked_oldest_at, 5

      month = Usage.new(days: 30)
      assert_equal [ 30, 5, 19 ], [ month.days, month.asks, month.searches ]
      assert_equal 7, Usage.new(days: 12).days
    end
  end

  private

    def asked(feed, reason, seconds:, ago:)
      Analysis.create!(feed: feed, cause: "ask", status: "done", question: "q", created_at: ago.ago,
                       finished_at: ago.ago + seconds, steps: { "answer" => { "result" => { "said" => "a", "reason" => reason } } })
    end
end
