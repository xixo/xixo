require "test_helper"

class EmailPreviewTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "preview-#{SecureRandom.hex(4)}", name: "Previews")
  end

  test "a preview names the sender, the subject, the first new words, and what is attached" do
    Tenant.switch(@tenant) do
      preview = EmailPreview.of(email(
        "headers" => { "from" => "Ash Park <ash@example.invalid>, bea@example.invalid", "subject" => "Roof",
                       "date" => "2026-03-17T10:00:00Z" },
        "text" => "From: Ash Park <ash@example.invalid>\nSubject: Roof\n\nThursday works.\n\nBring the ladder." \
                  "\n\n## Earlier in the thread\n\nCan you do Thursday?",
        "attachments" => [ { "filename" => "quote.pdf" }, { "filename" => "roof.jpg" } ]
      ))

      assert_equal "Ash Park", preview.sender
      assert_equal "ash@example.invalid", preview.sender_address
      assert_equal "Roof", preview.subject
      assert_equal Time.utc(2026, 3, 17, 10), preview.sent_at
      assert_equal "Thursday works. Bring the ladder.", preview.opening
      assert_equal 2, preview.attachments
    end
  end

  test "an email with no name, no subject, and no text still has a preview" do
    Tenant.switch(@tenant) do
      preview = EmailPreview.of(email("headers" => { "from" => "ash@example.invalid" }))

      assert_equal "ash@example.invalid", preview.sender
      assert_nil preview.subject
      assert_nil preview.opening
      assert_equal 0, preview.attachments
    end
  end

  test "anything other than an email has no preview" do
    Tenant.switch(@tenant) do
      assert_nil EmailPreview.of(create_feed(mime: "text/plain", locator_key: "notes.txt"))
    end
  end

  test "a row counts the messages in its thread that its reader can read" do
    Tenant.switch(@tenant) do
      first = email("thread" => { "ids" => %w[t1@example.invalid] })
      second = email("thread" => { "ids" => %w[t2@example.invalid t1@example.invalid] })
      hidden = email("thread" => { "ids" => %w[t3@example.invalid t2@example.invalid] })
      hidden.update!(readers: [ "ada" ])
      alone = email("thread" => { "ids" => %w[u1@example.invalid] })

      assert_equal({ first.id => 2, second.id => 2, alone.id => 1 }, messages("bob"))
      assert_equal({ first.id => 2, second.id => 3, hidden.id => 2, alone.id => 1 }, messages("ada"))
    end
  end

  test "an email with no summary yet shows its first words in place of one" do
    Tenant.switch(@tenant) do
      feed = email("headers" => { "from" => "ash@example.invalid" }, "text" => "From: ash@example.invalid\n\nThursday works.")
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" ")))
      result = XixoSchema.execute("{ feed(id: \"#{feed.id}\") { summary } }",
                                  context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })

      assert_equal "Thursday works.", result.dig("data", "feed", "summary")
    end
  end

  private

    def messages(subject)
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => subject, "scope" => Grant::SCOPES.join(" ")))
      result = XixoSchema.execute("{ feeds(types: [\"#{Feed::FILE}\"]) { nodes { id email { messages } } } }",
                                  context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })

      result.dig("data", "feeds", "nodes").to_h { |node| [ node["id"].to_i, node.dig("email", "messages") ] }
    end

    def email(results)
      feed = create_feed(mime: EmailPreview::MIME, locator_key: "#{SecureRandom.hex(4)}.eml")
      analysis = Analysis.open!(feed: feed, cause: "manual")
      results.each { |name, result| analysis.write_step!(name, { "result" => result }) }
      analysis.finished!
      feed.reload
    end
end
