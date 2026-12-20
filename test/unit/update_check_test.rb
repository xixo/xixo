require "test_helper"

class UpdateCheckTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "checked-#{SecureRandom.hex(4)}", name: "Checked")
    connection.execute("DELETE FROM ar_internal_metadata WHERE key LIKE 'xixo_release:%'")
    @health = Health.method(:checks)
    Health.define_singleton_method(:checks) { { database: true, search: true, queue: false, worker: true } }
  end

  teardown do
    held = @health
    Health.define_singleton_method(:checks) { held.call }
    connection.execute("DELETE FROM ar_internal_metadata WHERE key LIKE 'xixo_release:%'")
  end

  test "the checks wait until the build has run for five minutes, then run once for it" do
    SchemaRelease.record!

    Tenant.switch(@tenant) do
      assert_not uncached { UpdateCheck.due? }

      travel UpdateCheck::SETTLE + 1.second do
        assert uncached { UpdateCheck.due? }

        CheckAfterUpdateJob.perform_now

        assert_not uncached { UpdateCheck.due? }
        assert_equal SchemaRelease.version, UpdateCheck.current.version
      end
    end
  end

  test "each check says what happened, and a missing link on the server or default is a failure" do
    held = Tenant.switch(@tenant) { UpdateCheck.run! }

    assert held.finished_at.present?
    assert held.failed?
    assert_equal %w[database search queue hub storage models], held.checks.pluck("key")
    assert_equal [ true, true, false, false, false, false ], held.checks.pluck("ok")
    assert_equal [ "The database answered.", "Search answered.", "A job has waited more than ten minutes.",
                   "The xixo server's xixo link has not enrolled.", "No storage takes drops.", "No model server takes questions." ],
                 held.checks.pluck("says")
  end

  test "the default storage is asked for real" do
    Tenant.switch(@tenant) do
      Resource::Database.create!(key: "kept", name: "Kept").make_default_storage!
      held = UpdateCheck.run!

      assert_equal({ "ok" => true, "says" => "Kept answered." }, held.checks.find { |line| line["key"] == "storage" }.slice("ok", "says"))
      assert Resource.find_by(key: "kept").checked_at.present?
    end
  end

  test "the model server analysis uses is asked, marked as the default or not" do
    Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(
        key: "ollama", name: "Local models",
        details: { "base_url" => "http://127.0.0.1:9", "models" => { "default" => "llama3.1:8b" } }
      )
      held = UpdateCheck.run!.checks.find { |line| line["key"] == "models" }

      assert_equal false, held["ok"]
      assert_match(/\ALocal models (is offline|did not answer)/, held["says"])
      assert Resource.find_by(key: "ollama").checked_at.present?
    end
  end

  test "a tenant keeps the last twenty" do
    Tenant.switch(@tenant) do
      21.times { |index| UpdateCheck.create!(version: "0.0.#{index}", started_at: index.minutes.ago) }
      UpdateCheck.run!

      assert_equal UpdateCheck::KEPT, UpdateCheck.count
      assert_not UpdateCheck.exists?(version: "0.0.20")
    end
  end

  private

    def connection = ActiveRecord::Base.connection
    def uncached(&) = ActiveRecord::Base.uncached(&)
end
