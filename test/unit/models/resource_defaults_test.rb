require "test_helper"

class ResourceDefaultsTest < ActiveSupport::TestCase
  setup { @tenant = Tenant.create!(subdomain: "defaults-#{SecureRandom.hex(4)}", name: "Defaults") }

  test "a new catalog gets every default once, for everyone" do
    within do
      assert_equal Resource::Defaults::ALL.size, offered.size
      assert_empty offered
      assert_equal Resource::Defaults::ALL.map(&:key).sort, Resource.shared.active.pluck(:type).sort
    end
  end

  test "one that was put away or deleted is not attached again" do
    within do
      offered
      Resource::Weather.sole.put_away
      Resource::Curl.sole.tap(&:put_away).delete!

      assert_empty offered
      assert_not Resource::Weather.active.exists?
      assert_not Resource::Curl.exists?
    end
  end

  test "a catalog from before the list keeps its own, and gets only what it never had" do
    within do
      Resource::Weather.create!(key: "forecast", name: "Forecast", details: { "units" => "imperial" })
      Resource::Places.create!(key: "places", name: "Places", archived_at: Time.current)
      AuditEvent.record(channel: "graphql", action: "delete_resource", status: "ok",
                        arguments: { "type" => "web", "key" => "web" })

      assert_equal %w[curl feedback musicbrainz video-details], offered.map(&:type).sort
      assert_equal "forecast", Resource::Weather.sole.key
    end
  end

  test "one a person attached for themselves stays theirs, beside the one for everyone" do
    within do
      Resource::Musicbrainz.create!(key: "musicbrainz", name: "Mine", owner_subject: "ada")
      offered

      assert_equal "musicbrainz-2", Resource::Musicbrainz.shared.sole.key
      assert_equal "Mine", Resource::Musicbrainz.find_by!(owner_subject: "ada").name
    end
  end

  test "a default added in a later release reaches a catalog that has the others" do
    within do
      offered
      Resource::Musicbrainz.sole.tap(&:put_away).delete!
      AuditEvent.delete_all
      @tenant.update!(defaults_offered: @tenant.defaults_offered - [ "musicbrainz" ])

      assert_equal [ "musicbrainz" ], offered.map(&:type)
    end
  end

  test "turning one off puts away every one for everyone, and turning it on brings the last back" do
    within do
      offered
      Resource::Weather.create!(key: "second", name: "Second")
      Resource::Defaults.switch!("weather", false)
      assert_not Resource::Weather.active.exists?

      Resource::Defaults.switch!("weather", true)
      assert_equal 1, Resource::Weather.active.count

      Resource::Weather.find_each { |held| held.put_away && held.delete! }
      Resource::Defaults.switch!("weather", true)
      assert_equal 1, Resource::Weather.active.count
      assert_raises(Resource::Refused) { Resource::Defaults.switch!("s3", true) }
    end
  end

  private

    def within(&) = Tenant.switch(@tenant, &)
    def offered = Resource::Defaults.offer!(@tenant)
end
