require "test_helper"

class ResourceLockedTest < ActiveSupport::TestCase
  LIMIT = 1000

  setup do
    @tenant = Tenant.create!(subdomain: "lock-#{SecureRandom.hex(4)}", name: "Locked")
  end

  def declaring(**overrides)
    {
      "hosted" => {
        "type" => "s3", "name" => "Files", "default_storage" => true, "locked" => true, "limit" => LIMIT,
        "settings" => {
          "endpoint" => FakeS3::ENDPOINT, "prefix" => "%{tenant}/",
          "access_key_id" => "k", "secret_access_key" => "s"
        }
      }.merge(overrides)
    }
  end

  def hosted
    Resource.find_by!(key: "hosted")
  end

  def place(resource, key, size)
    feed = Feed.create!(type: Feed::FILE, key: key, title: key)
    Reference.create!(feed: feed, resource: resource, locator_key: key, locator: {}, mime: "text/plain", size: size)
  end

  test "a declaration locks a resource, limits it, and keeps each tenant to its own folder" do
    other = Tenant.create!(subdomain: "lock-#{SecureRandom.hex(4)}", name: "Elsewhere")

    [ @tenant, other ].each do |held|
      Tenant.switch(held) do
        Resource.declare!(declaring)

        assert_predicate hosted, :locked?
        assert_predicate hosted, :default_storage?
        assert_equal LIMIT, hosted.byte_limit
        assert_equal "#{held.subdomain}/", hosted.details["prefix"]
      end
    end
  end

  test "nobody in the tenant changes what a locked resource points at" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)

      moved = hosted
      moved.details = moved.details.merge("prefix" => "another-tenant/")

      assert_not moved.save
      assert_match(/set by whoever runs this xixo/, moved.errors.full_messages.to_sentence)
      assert_equal "#{@tenant.subdomain}/", hosted.details["prefix"]

      assert_not hosted.update(credentials: { "access_key_id" => "theirs", "secret_access_key" => "theirs" })
      assert_not hosted.update(byte_limit: LIMIT * 1000)
      assert_not hosted.update(locked: false)
      assert_not hosted.update(key: "renamed")
    end
  end

  test "a locked resource is not archived and not deleted" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)

      assert_not hosted.put_away
      assert_raises(Resource::Refused) { hosted.remove! }
      assert_raises(Resource::Refused) { hosted.delete! }
      assert_predicate hosted, :present?
    end
  end

  test "a locked resource can still be renamed and stop being the default" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)

      assert hosted.update(name: "Cloud")
      assert hosted.update(default_storage: false)
    end
  end

  test "a resource somebody attaches cannot lock itself" do
    Tenant.switch(@tenant) do
      made = Resource::S3.new(key: "mine", locked: true, details: { "endpoint" => FakeS3::ENDPOINT },
                              credentials: { "access_key_id" => "k", "secret_access_key" => "s" })

      assert_not made.save
    end
  end

  test "the next declaration changes a locked resource" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)
      Resource.declare!(declaring("limit" => LIMIT * 2))

      assert_equal LIMIT * 2, hosted.byte_limit
    end
  end

  test "a full resource takes no file that would pass its limit" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)
      place(hosted, "held.txt", LIMIT - 10)

      assert_equal LIMIT - 10, hosted.used_bytes
      assert_includes Resource.placeable("text/plain", size: 10), hosted
      assert_not_includes Resource.placeable("text/plain", size: 11), hosted

      hosted.upload("#{@tenant.subdomain}/fits.txt", "0123456789")

      failure = assert_raises(Resource::Full) { hosted.upload("#{@tenant.subdomain}/over.txt", "0123456789a") }

      assert_equal "Files is full", failure.message
    end
  end

  test "an upload past the limit is refused before it is staged, and says why" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)
      place(hosted, "held.txt", LIMIT - 10)

      failure = assert_no_difference -> { Feed.count } do
        assert_raises(Intake::Unusable) { Intake.write!(path: "over.txt", body: "0123456789a") }
      end

      assert_equal "Files is full", failure.message
    end
  end

  test "files that wait to be placed count toward the limit" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)

      Intake.write!(path: "first.txt", body: "a" * 600)

      assert_raises(Intake::Unusable) { Intake.write!(path: "second.txt", body: "b" * 600) }

      Intake.write!(path: "third.txt", body: "c" * 400)
    end
  end

  test "one tenant's files do not count toward another tenant's limit" do
    other = Tenant.create!(subdomain: "lock-#{SecureRandom.hex(4)}", name: "Elsewhere")

    Tenant.switch(@tenant) do
      Resource.declare!(declaring)
      Intake.write!(path: "first.txt", body: "a" * 900)
    end

    Tenant.switch(other) do
      Resource.declare!(declaring)
      Intake.write!(path: "first.txt", body: "a" * 900)
    end
  end

  test "a file placed in a resource with a folder lands inside the folder" do
    other = Tenant.create!(subdomain: "lock-#{SecureRandom.hex(4)}", name: "Elsewhere")

    placed = [ @tenant, other ].map do |held|
      Tenant.switch(held) do
        Resource.declare!(declaring)

        Placement.new(Intake.write!(path: "notes/same.txt", body: "from #{held.subdomain}").feed).settled!
      end
    end

    assert_equal [ "#{@tenant.subdomain}/notes/same.txt", "#{other.subdomain}/notes/same.txt" ], placed.map(&:locator_key)
    assert_equal placed.map(&:locator_key), placed.map { |reference| reference.locator["key"] }
  end

  test "object storage refuses a write outside its folder" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring)

      assert_raises(Resource::Refused) { hosted.upload("another-tenant/notes.txt", "theirs") }
      assert_raises(ArgumentError) { hosted.command_put(key: "another-tenant/notes.txt", body: "theirs") }
    end
  end

  test "a resource with no limit takes any size" do
    Tenant.switch(@tenant) do
      Resource.declare!(declaring("limit" => nil))

      assert_nil hosted.byte_limit
      Intake.write!(path: "big.txt", body: "a" * (LIMIT * 5))
    end
  end
end
