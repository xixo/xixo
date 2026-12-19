require "test_helper"

class PlaceStagedJobTest < ActiveSupport::TestCase
  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "stuck-#{SecureRandom.hex(4)}", name: "Stuck")

    Tenant.switch(@tenant) do
      @shelf = Resource::Database.create!(key: "shelf", name: "Shelf")
      @shelf.make_default_storage!
    end
  end

  test "a file is stored whatever became of its analysis" do
    feeds = Tenant.switch(@tenant) do
      [ nil, "queued", "parked", "failed", "cancelled" ].map do |status|
        staged("#{status || 'never'}.txt").tap do |feed|
          Analysis.create!(feed: feed, cause: "upload", status: status) if status
        end
      end
    end

    PlaceStagedJob.perform_now

    Tenant.switch(@tenant) do
      feeds.each do |feed|
        assert_not feed.reload.staged?, feed.key
        assert_equal @shelf, feed.reference.resource
        assert_equal feed.key, feed.reference.download.read
      end
    end
  end

  test "a file being read right now is left for the next round" do
    feed = Tenant.switch(@tenant) do
      staged("march.txt").tap { |held| Analysis.create!(feed: held, cause: "upload", status: "running") }
    end

    PlaceStagedJob.perform_now

    Tenant.switch(@tenant) { assert feed.reload.staged? }
  end

  test "a file nothing accepts stays staged and does not stop the rest" do
    big, small = Tenant.switch(@tenant) do
      @shelf.update_columns(serving: @shelf.serving.merge("up_to" => 10))
      [ staged("a file with a long name.txt"), staged("a.txt") ]
    end

    PlaceStagedJob.perform_now

    Tenant.switch(@tenant) do
      assert big.reload.staged?
      assert_not small.reload.staged?
    end
  end

  test "storage that cannot be reached is given up on for this round, and nothing is lost" do
    feeds = Tenant.switch(@tenant) { Array.new(5) { |n| staged("#{n}.txt") } }
    tries = 0
    original = Resource::Database.instance_method(:upload)
    Resource::Database.define_method(:upload) do |*|
      tries += 1
      raise Resource::Failed, "offline"
    end

    PlaceStagedJob.perform_now

    assert_equal PlaceStagedJob::MOST_FAILURES, tries
    Tenant.switch(@tenant) { assert feeds.all? { |feed| feed.reload.staged? } }
  ensure
    Resource::Database.define_method(:upload, original) if original
  end

  private

    def staged(path)
      Feed.create!(type: Feed::FILE, key: path, title: path).tap do |feed|
        Staged.stage!(feed, path: path, body: path, mime: "text/plain")
      end
    end
end
