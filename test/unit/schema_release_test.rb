require "test_helper"

class SchemaReleaseTest < ActiveSupport::TestCase
  AHEAD = "99990101000000".freeze

  setup do
    connection.execute("DELETE FROM ar_internal_metadata WHERE key LIKE 'xixo_release:%'")
  end

  teardown do
    connection.execute("DELETE FROM ar_internal_metadata WHERE key LIKE 'xixo_release:%'")
    connection.execute("DELETE FROM schema_migrations WHERE version = '#{AHEAD}'")
  end

  test "a boot records the migrations this build knows under its version" do
    SchemaRelease.record!

    held = uncached { SchemaRelease.recorded }.sole
    assert_equal SchemaRelease.version, held.version
    assert_equal SchemaRelease.known.max, held.latest
    assert_in_delta Time.current, Time.iso8601(held.at), 5
  end

  test "a build has run since its own last start, whatever other builds recorded" do
    assert_nil uncached { SchemaRelease.running_since }

    record("9.9.0", latest: 1, at: 1.minute.ago)
    record(SchemaRelease.version, latest: 1, at: 1.hour.ago)

    assert_in_delta 1.hour.ago, uncached { SchemaRelease.running_since }, 5
  end

  test "after a rollback the note says what the database holds from the newer build" do
    assert_nil uncached { SchemaRelease.migration_note }

    connection.execute("INSERT INTO schema_migrations (version) VALUES ('#{AHEAD}')")
    assert_equal "The database holds 1 migration from a newer build that this build does not have. " \
                 "A release adds to the database and removes one release later, so this build runs on it.",
                 uncached { SchemaRelease.migration_note }

    record("9.9.0", latest: AHEAD.to_i)
    assert_match(/from 9\.9\.0 that/, uncached { SchemaRelease.migration_note })
  end

  test "only the newest records are kept" do
    (SchemaRelease::MOST + 5).times { |n| record("0.0.#{n}", latest: n, at: (n + 10).days.ago) }

    SchemaRelease.record!

    kept = uncached { SchemaRelease.recorded }
    assert_equal SchemaRelease::MOST, kept.size
    assert_includes kept.map(&:version), SchemaRelease.version
    assert_not_includes kept.map(&:version), "0.0.#{SchemaRelease::MOST + 4}"
  end

  private

    def connection = ActiveRecord::Base.connection

    def uncached(&) = ActiveRecord::Base.uncached(&)

    def record(version, latest:, at: Time.current)
      ActiveRecord::Base.connection_pool.internal_metadata["xixo_release:#{version}"] = { latest: latest, at: at.utc.iso8601 }.to_json
    end
end
