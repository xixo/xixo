require "test_helper"

class PlacementTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "place-#{SecureRandom.hex(4)}", name: "Placement")

    Tenant.switch(@tenant) do
      @default = Resource::Database.create!(key: "shelf", name: "Shelf")
      @default.make_default_storage!
      @archive = Resource::Database.create!(key: "archive", name: "Archive")
    end
  end

  test "a staged file is placed where it was told, with the reason, and the staged copy goes" do
    Tenant.switch(@tenant) do
      feed = staged("receipts/march.txt", "paid")
      analysis = Analysis.open!(feed: feed, cause: "upload")

      reference = Placement.new(feed, analysis: analysis).place!(@archive, reason: "it is a receipt")

      assert_equal @archive, reference.resource
      assert_equal "receipts/march.txt", reference.locator_key
      assert_equal "paid", reference.download.read
      assert_equal 4, reference.size
      assert_not feed.reload.staged?
      assert_equal 0, ActiveStorage::Blob.count
      assert_equal({ "resource" => "archive", "path" => "receipts/march.txt", "by" => "agent",
                     "reason" => "it is a receipt" }, analysis.reload.step_result("placement"))
    end
  end

  test "a place that does not accept the file is refused and the file stays staged" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "paid")
      children = Resource.internal!(:children)

      assert_raises(Placement::Refused) { Placement.new(feed).place!(children, reason: "why not") }
      assert feed.reload.staged?
    end
  end

  test "an archived store is not a candidate" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "paid")
      @archive.update!(archived_at: Time.current)

      assert_equal [ "shelf" ], Placement.candidates(feed).pluck(:key)
    end
  end

  test "a path another feed already holds there is not overwritten" do
    Tenant.switch(@tenant) do
      first = staged("march.txt", "first")
      Placement.new(first).place!(@default, reason: "first")

      second = Feed.create!(type: Feed::FILE, key: "march.txt", title: "march.txt")
      Staged.stage!(second, path: "march.txt", body: "second", mime: "text/plain")
      reference = Placement.new(second).place!(@default, reason: "second")

      assert_equal "march-#{second.id}.txt", reference.locator_key
      assert_equal "first", first.reference.download.read
    end
  end

  test "settling places what nobody placed in default storage, and leaves a placed file alone" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "paid")

      assert_equal @default, Placement.new(feed).settled!.resource
      assert_nil Placement.new(feed).settled!
    end
  end

  test "a file someone else stored in the meantime is not stored twice" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "paid")
      stale = Feed.find(feed.id)
      stale.staged

      stored = Placement.new(feed).now!

      assert_equal stored, Placement.new(stale).place!(@archive, reason: "late")
      assert_equal 1, feed.references.originals.count
    end
  end

  test "settling with nowhere to go says so and keeps the file staged" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "paid")
      Resource.update_all(archived_at: Time.current)

      assert_raises(Placement::Nowhere) { Placement.new(feed).settled! }
      assert feed.reload.staged?
    end
  end

  test "where a file was put is not part of what it says, so search does not find it by its shelf" do
    Tenant.switch(@tenant) do
      feed = staged("receipts/march.txt", "paid")
      analysis = Analysis.open!(feed: feed, cause: "upload")

      Placement.new(feed, analysis: analysis).place!(@archive, reason: "it is a receipt")

      assert_empty analysis.reload.extracted
    end
  end

  test "the analysis reads a staged file before it has a reference" do
    Tenant.switch(@tenant) do
      feed = staged("march.txt", "the March rent is paid")
      analysis = Analysis.open!(feed: feed, cause: "upload")

      Analyzer.for(feed, analysis: analysis).run

      assert_equal "the March rent is paid", analysis.reload.step_result("text")
      assert_not_nil feed.analyzed_at
    end
  end

  test "a file the default storage is too small for lands where big files go, before anything else" do
    Tenant.switch(@tenant) do
      @default.update_columns(serving: @default.serving.merge("up_to" => 10))
      @archive.make_default_large_files!
      feed = staged("holiday.mov", "x" * 20)
      analysis = Analysis.open!(feed: feed, cause: "upload")

      reference = Placement.new(feed, analysis: analysis).oversized!

      assert_equal @archive, reference.resource
      assert_equal "big files land in archive", analysis.reload.step_result("placement")["reason"]
      assert_not feed.reload.staged?
    end
  end

  test "a file the default storage has room for goes there, and not where big files go" do
    Tenant.switch(@tenant) do
      @archive.make_default_large_files!
      feed = staged("note.txt", "small")

      assert_nil Placement.new(feed).oversized!
      assert feed.reload.staged?
      assert_equal @default, Placement.new(feed).settled!.resource
    end
  end

  test "settling a big file with no place for big files takes the first place with room" do
    Tenant.switch(@tenant) do
      @default.update_columns(serving: @default.serving.merge("up_to" => 10))
      feed = staged("holiday.mov", "x" * 20)

      assert_nil Placement.new(feed).oversized!
      assert_equal @archive, Placement.new(feed).settled!.resource
    end
  end

  test "a folder a machine shares read-only is never where a file settles" do
    Tenant.switch(@tenant) do
      @default.update_columns(serving: @default.serving.merge("up_to" => 10))
      Resource.where(id: @archive.id).update_all(archived_at: Time.current)
      disk_folder(Dir.mktmpdir("attic"), key: "attic", name: "Attic", writable: false)
      feed = staged("holiday.mov", "x" * 20)

      assert_raises(Placement::Nowhere) { Placement.new(feed).settled! }
      assert feed.reload.staged?
    end
  end

  test "a folder held for a machine's operators takes a file one of them adds, and no one else's" do
    Tenant.switch(@tenant) do
      @default.update_columns(serving: @default.serving.merge("up_to" => 10))
      Resource.where(id: @archive.id).update_all(archived_at: Time.current)
      attic = disk_folder(Dir.mktmpdir("attic"), key: "attic", name: "Attic", for_operators: true)
      attic.via.update!(details: attic.via.details.merge("operators" => [ "alice" ]))

      strangers = staged("holiday.mov", "x" * 20)
      Current.set(grant: person("bob")) { Analysis.open!(feed: strangers, cause: "upload") }
      assert_raises(Placement::Nowhere) { Placement.new(strangers).settled! }
      assert_equal [], Placement.candidates(strangers, by: person("bob")).to_a

      feed = staged("holiday.mov", "x" * 20)
      Current.set(grant: person("alice")) { Analysis.open!(feed: feed, cause: "upload") }
      assert_equal [ attic ], Placement.candidates(feed, by: person("alice")).to_a
      assert_equal attic, Placement.new(feed).settled!.resource
      assert_not feed.reload.staged?
    end
  end

  private

    def person(subject)
      Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => subject, "scope" => Grant::SIGN_IN.join(" ")))
    end

    def staged(path, body)
      feed = Feed.create!(type: Feed::FILE, key: File.basename(path), title: File.basename(path))
      Staged.stage!(feed, path: path, body: body, mime: MimeType.for_filename(path))
      feed
    end
end
