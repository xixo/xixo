require "test_helper"

class FeedSliceTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "slice-#{SecureRandom.hex(4)}", name: "Slice")
  end

  test "within is a span before now, and only one of the four" do
    travel_to Time.zone.parse("2026-11-29 12:00:00 UTC") do
      narrowed = Feed::Slice.new(within: "week", grant: nil)

      assert_equal Time.zone.parse("2026-11-22 12:00:00 UTC"), narrowed.since
      assert_equal({ within: "week" }, narrowed.to_h)
      assert_equal({ "within" => "week" }, narrowed.stored)
      assert_equal({ "since" => "2026-11-22T12:00:00Z" }, narrowed.settled)
    end

    refused = assert_raises(ArgumentError) { Feed::Slice.new(within: "fortnight", grant: nil) }
    assert_match(/within is one of day, week, month, year, not fortnight/, refused.message)
  end

  test "a settled slice names the resources it resolved, so a job applies it without a grant" do
    Tenant.switch(@tenant) do
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "ada", "scope" => Grant::SIGN_IN.join(" ")))
      box = Resource::S3.create!(key: "box", details: { "endpoint" => "http://127.0.0.1:1" },
                                 credentials: { "access_key_id" => "k", "secret_access_key" => "s" })
      bucket = Resource::S3.create!(key: "bucket", details: { "endpoint" => "http://127.0.0.1:1" },
                                    credentials: { "access_key_id" => "k", "secret_access_key" => "s" })
      kept = kept("plan.pdf", at: box, mime: "application/pdf")
      kept("notes.txt", at: bucket, mime: "text/plain")

      settled = Feed::Slice.new(resource_id: box.id, kind: "pdf", grant: grant).settled

      assert_equal({ "resource_ids" => [ box.id ], "kind" => "pdf" }, settled)
      assert_equal [ kept ], Feed.matching("slice" => settled).to_a
      assert_equal [ kept ], Feed::Slice.from(settled, grant: nil).apply(Feed.all).to_a
      assert_equal [], Feed.matching("slice" => settled.merge("kind" => "text")).to_a
    end
  end

  test "a slice names several kinds at once, and keeps one kind as kind" do
    several = Feed::Slice.new(kinds: %w[image video], grant: nil)

    assert_equal({ kinds: %w[image video] }, several.to_h)
    assert_equal({ "kinds" => %w[image video] }, several.stored)
    assert_nil several.kind

    one = Feed::Slice.new(kinds: %w[pdf], grant: nil)

    assert_equal({ kind: "pdf" }, one.to_h)
    assert_equal "pdf", one.kind
    assert_equal %w[image pdf], Feed::Slice.new(kind: "pdf", kinds: %w[image pdf], grant: nil).kinds

    refused = assert_raises(ArgumentError) { Feed::Slice.new(kinds: %w[image poem], grant: nil) }
    assert_match(/kind is one of .*, not poem/, refused.message)
  end

  test "counts are tallied part by part, so asking for one kind of count runs only its queries" do
    Tenant.switch(@tenant) do
      counts = Feed::Slice.new(grant: nil).counts(Feed.all)

      assert_queries_match(/analyses/, count: 0) { counts.kind }
      assert_queries_match(/analyses/) { counts.analysis }
      assert_equal %i[where analysis kind when], counts.to_h.keys
    end
  end

  private

    def kept(key, at:, mime:)
      feed = Feed.create!(type: Feed::FILE, key: key, title: key)
      Reference.record!(feed: feed, resource: at, locator_key: key, locator: { "key" => key }, mime: mime)
      feed
    end
end
