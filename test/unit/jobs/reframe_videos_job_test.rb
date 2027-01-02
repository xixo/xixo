require "test_helper"

class ReframeVideosJobTest < ActiveSupport::TestCase
  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "reframe-#{SecureRandom.hex(4)}", name: "Reframe")

    Tenant.switch(@tenant) do
      @storage = Resource::Database.create!(key: "disk", name: "Storage")
      @storage.make_default_storage!
      @film = video("film.mp4", [ 292.5, 877.5, 1462.5 ])
      @clip = video("clip.mp4", [ 5.0, 15.0 ])
    end

    FakeLink.script = lambda do |*|
      FakeLink.extracted({}, files: [ 600, 1200 ].map { |at| { role: "frame", name: "frame-#{at}.jpg", at: at } }, extractor: "media")
    end
  end

  test "a long video with frames from an earlier release gets one every ten minutes, and nothing else is read" do
    ReframeVideosJob.perform_now

    Tenant.switch(@tenant) do
      assert_equal [ 600.0, 1200.0 ], moments(@film)
      assert_equal [ 5.0, 15.0 ], moments(@clip)
      assert_equal 1, FakeLink.asked.size
      assert_equal %w[metadata derived signal transcript], FakeLink.asked.sole.args["skip"]
    end

    ReframeVideosJob.perform_now

    assert_equal 1, FakeLink.asked.size, "a video with the new frames is left alone"
  end

  test "a machine that keeps the earlier frames is not asked" do
    FakeLink.local.moments = false

    ReframeVideosJob.perform_now

    Tenant.switch(@tenant) { assert_equal [ 292.5, 877.5, 1462.5 ], moments(@film) }
    assert_empty FakeLink.asked
  end

  private

    def video(name, frames)
      feed = Feed.create!(type: Feed::FILE, key: name, title: name)
      Staged.stage!(feed, path: name, body: "video", mime: "video/mp4")
      store = Resource.internal!(:derived)
      frames.each_with_index do |at, index|
        key = "#{feed.id}/frame-0#{index}.jpg"
        Reference.record!(feed: feed, resource: store, locator: store.upload(key, "jpeg").merge("at" => at),
                          locator_key: key, role: Reference::FRAME, mime: Reference::RENDERED_AS)
      end
      feed
    end

    def moments(feed)
      feed.references.reload.in_role(Reference::FRAME).map { |held| held.locator["at"].to_f }.sort
    end
end
