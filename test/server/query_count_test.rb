require "test_helper"

class QueryCountTest < ActiveSupport::TestCase
  ROW = "id type key title mime summary thumbnailUrl staged analyzedAt createdAt parent { id }".freeze

  setup do
    SearchIndex.reset!
  end

  test "a catalog page costs the same queries however many rows it holds" do
    few = counted(2) { "{ feeds(types: [\"#{Feed::FILE}\"]) { nodes { #{ROW} } } }" }
    many = counted(12) { "{ feeds(types: [\"#{Feed::FILE}\"]) { nodes { #{ROW} } } }" }

    assert_equal few, many
  end

  test "a page of email costs the same queries however many messages and threads it holds" do
    row = "#{ROW} email { sender subject sentAt opening attachments messages }"
    few = counted(2, email: true) { "{ feeds(types: [\"#{Feed::FILE}\"]) { nodes { #{row} } } }" }
    many = counted(12, email: true) { "{ feeds(types: [\"#{Feed::FILE}\"]) { nodes { #{row} } } }" }

    assert_equal few, many
  end

  test "an item's page costs the same queries however many tags it has" do
    few = counted(2, tagged: true) { |item| "{ feed(id: \"#{item.id}\") { #{ROW} tags { #{ROW} } children { #{ROW} } } }" }
    many = counted(12, tagged: true) { |item| "{ feed(id: \"#{item.id}\") { #{ROW} tags { #{ROW} } children { #{ROW} } } }" }

    assert_equal few, many
  end

  test "the resources page costs the same queries however many resources each machine holds" do
    page = "{ resources { id key machineId itemsCount via machine { services { kind port } } } }"
    few = resources_counted(1) { page }
    many = resources_counted(6) { page }

    assert_equal few, many
  end

  private

    def resources_counted(rows)
      tenant = Tenant.create!(subdomain: "counted-#{SecureRandom.hex(4)}", name: "Counted")
      grant = Grant.new(tenant: tenant, claims: Masks::Client::Claims.new("sub" => "ada", "scope" => Grant::SCOPES.join(" ")))

      Tenant.switch(tenant) do
        local = Resource::Machine.local!
        rows.times do |index|
          Resource::OpenaiCompatible.create!(key: "ollama-#{index}", via: local, details: { "base_url" => "http://127.0.0.1:#{11_434 + index}/v1" })
        end
      end

      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:sql].match?(/\A(SET|RESET|SELECT set_config)/) }

      Tenant.switch(tenant) do
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
          result = XixoSchema.execute(yield, context: { tenant: tenant, tenant_id: tenant.id, grant: grant })
          assert_nil result["errors"]
        end
      end

      count
    end

    def counted(rows, tagged: false, email: false)
      tenant = Tenant.create!(subdomain: "counted-#{SecureRandom.hex(4)}", name: "Counted")
      grant = Grant.new(tenant: tenant, claims: Masks::Client::Claims.new("sub" => "ada", "scope" => Grant::SCOPES.join(" ")))

      item = Tenant.switch(tenant) do
        held = Array.new(rows) do |index|
          if email
            create_feed(mime: "message/rfc822", locator_key: "#{index}.eml").tap { |feed| analyze_email(feed, index) }
          else
            create_feed(mime: "text/plain", locator_key: "#{index}.txt").tap { |feed| analyze(feed) }
          end
        end
        held.drop(1).each { |tag| held.first.connect!(Feed.create!(type: Feed::TAG, key: "tag #{tag.id}")) } if tagged
        held.first
      end

      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:sql].match?(/\A(SET|RESET|SELECT set_config)/) }

      Tenant.switch(tenant) do
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
          result = XixoSchema.execute(yield(item), context: { tenant: tenant, tenant_id: tenant.id, grant: grant })
          assert_nil result["errors"]
        end
      end

      count
    end

    def analyze(feed)
      Analysis.open!(feed: feed, cause: "manual").finished!
    end

    def analyze_email(feed, index)
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("headers", { "result" => { "from" => "Ash <ash@example.invalid>", "subject" => "Roof #{index}" } })
      analysis.write_step!("thread", { "result" => { "ids" => [ "m#{index}@example.invalid", "t#{index / 3}@example.invalid" ] } })
      analysis.write_step!("attachments", { "result" => [ { "filename" => "#{index}.pdf" } ] })
      analysis.write_step!("text", { "result" => "From: Ash\n\nMessage #{index}." })
      analysis.finished!
    end
end
