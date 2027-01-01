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

  test "an email keeps the ids of its thread, and loses them when a later analysis finds none" do
    Tenant.switch(@tenant) do
      feed = email("thread" => { "ids" => [ "t1@example.invalid", 7, "t0@example.invalid" ] })

      assert_equal %w[t1@example.invalid t0@example.invalid], feed.thread_ids

      again = Analysis.open!(feed: feed, cause: "manual")
      again.write_step!("thread", { "result" => { "ids" => [] } })
      again.finished!

      assert_nil feed.reload.thread_ids
      assert_empty feed.thread
    end
  end

  test "counting the messages in a thread reads no analysis" do
    Tenant.switch(@tenant) do
      email("thread" => { "ids" => %w[t1@example.invalid] })
      email("thread" => { "ids" => %w[t2@example.invalid t1@example.invalid] })
      previews = Feed.all.map { |feed| EmailPreview.new(feed) }
      read = []
      listener = ->(*, payload) { read << payload[:sql] if payload[:sql].include?('"analyses"') }

      sizes = ActiveSupport::Notifications.subscribed(listener, "sql.active_record") do
        GraphQL::Dataloader.with_dataloading { |loader| loader.with(Sources::ThreadSizes, "bob").load_all(previews) }
      end

      assert_equal [ 2, 2 ], sizes
      assert_empty read
    end
  end

  test "an email keeps who sent it, and senders lists each address with its latest name" do
    Tenant.switch(@tenant) do
      first = email("headers" => { "from" => "Ash Park <Ash@Example.invalid>", "date" => "2026-03-16T10:00:00Z" })
      email("headers" => { "from" => "\"Park, Ash\" <ash@example.invalid>", "date" => "2026-03-18T10:00:00Z" })
      email("headers" => { "from" => "bea@example.invalid, cy@example.invalid", "date" => "2026-03-17T10:00:00Z" })
      hidden = email("headers" => { "from" => "Dee <dee@example.invalid>", "date" => "2026-03-19T10:00:00Z" })
      hidden.update!(readers: [ "ada" ])
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" ")))

      assert_equal [ "ash@example.invalid", "Ash Park" ], [ first.sender, first.sender_name ]

      result = XixoSchema.execute(<<~GRAPHQL, context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })
        { senders { address name messages latestAt }
          feeds(sender: "ASH@example.invalid") { total nodes { id } } }
      GRAPHQL

      assert_nil result["errors"]
      assert_equal [ [ "ash@example.invalid", "Park, Ash", 2, "2026-03-18T10:00:00Z" ], [ "bea@example.invalid", nil, 1, "2026-03-17T10:00:00Z" ] ],
                   result.dig("data", "senders").map(&:values)
      assert_equal 2, result.dig("data", "feeds", "total")
      assert_equal first.id.to_s, result.dig("data", "feeds", "nodes").last["id"]
    end
  end

  test "checking mail starts one sync for each mailbox, and none while one is running" do
    Tenant.switch(@tenant) do
      Resource::Imap.create!(key: "box-#{SecureRandom.hex(4)}@localhost", name: "Mail",
                             details: { "host" => "localhost", "port" => 143, "ssl" => false },
                             credentials: { "username" => "someone", "password" => "irrelevant" })
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" ")))
      check = -> {
        XixoSchema.execute("mutation { checkMail(input: {}) { runs { id status } } }",
                           context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })
      }
      first = check.call
      again = check.call

      assert_nil first["errors"]
      assert_equal 1, first.dig("data", "checkMail", "runs").size
      assert_equal [], again.dig("data", "checkMail", "runs")
    end
  end

  test "an email that offers a way to unsubscribe, or takes no replies, is bulk" do
    Tenant.switch(@tenant) do
      letter = email("headers" => { "from" => "Ash Park <ash@example.invalid>" }, "text" => "Thursday works.")
      news = email("headers" => { "from" => "Shop <hello@example.invalid>" }, "text" => "Sale.\n\nUnsubscribe here.")
      notice = email("headers" => { "from" => "no-reply@example.invalid" }, "text" => "Your code is 1234.")
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" ")))
      result = XixoSchema.execute("{ feeds(sender: \"hello@example.invalid\") { nodes { email { bulk } } } }",
                                  context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })

      assert_equal [ false, true, true ], [ letter, news, notice ].map { |feed| feed.reload.bulk }
      assert_nil result["errors"]
      assert_equal true, result.dig("data", "feeds", "nodes", 0, "email", "bulk")
      assert_not Feed.bulk?("newsroom@example.invalid", nil)
      assert_not Feed.bulk?("ash@example.invalid", "Unsubscribe here.", { "subject" => "Fwd: Sale" })
      assert_equal false, Feed.bulk?("ash@example.invalid", "Unsubscribe here.", { "bulk" => "false" })
      assert Feed.bulk?("ash@example.invalid", "Thursday works.", { "bulk" => "true" })
      assert Feed.bulk?("no-reply@example.invalid", "Your code.", { "bulk" => "false" })

      again = Analysis.open!(feed: news, cause: "manual")
      again.write_step!("headers", { "result" => { "from" => "Shop <hello@example.invalid>" } })
      again.refiled!(tagged: false)
      assert_equal true, news.reload.bulk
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

  test "a synced email shows its sender, subject, and date before it is analyzed" do
    Tenant.switch(@tenant) do
      feed = Feed.create!(type: Feed::FILE, key: "INBOX/7/42", title: "Roof repair")
      Reference.record!(feed: feed, resource: scratch_resource, locator_key: "INBOX/7/42", mime: EmailPreview::MIME,
                        locator: { "uid" => 42, "from" => "Ash Park <ash@example.invalid>", "date" => "2026-03-17T10:00:00Z" })
      preview = EmailPreview.of(feed.reload)

      assert_equal "Ash Park", preview.sender
      assert_equal "Roof repair", preview.subject
      assert_equal Time.utc(2026, 3, 17, 10), preview.sent_at
    end
  end

  test "an uploaded email's file name is not its subject" do
    Tenant.switch(@tenant) do
      assert_nil EmailPreview.of(create_feed(mime: EmailPreview::MIME, locator_key: "roof.eml")).subject
    end
  end

  test "finishing an email's analysis keeps when it was sent" do
    Tenant.switch(@tenant) do
      feed = email("headers" => { "from" => "ash@example.invalid", "date" => "2019-05-01T08:30:00Z" })

      assert_equal Time.utc(2019, 5, 1, 8, 30), feed[:sent_at]
    end
  end

  test "an analysis with no usable date keeps the date the mailbox sync stored" do
    Tenant.switch(@tenant) do
      feed = create_feed(mime: EmailPreview::MIME, locator_key: "INBOX/7/43")
      feed.update_columns(sent_at: Time.utc(2025, 6, 1))
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("headers", { "result" => { "from" => "ash@example.invalid" } })
      analysis.finished!

      assert_equal Time.utc(2025, 6, 1), feed.reload[:sent_at]
    end
  end

  test "a page of only email lists the latest sent first, a page at a time" do
    Tenant.switch(@tenant) do
      old = email("headers" => { "date" => "2019-05-01T08:30:00Z" })
      newest = email("headers" => { "date" => "2026-03-17T10:00:00Z" })
      middle = email("headers" => { "date" => "2024-01-02T00:00:00Z" })
      undated = email("headers" => {})
      undated.update_columns(created_at: Time.utc(2020, 1, 1))
      create_feed(mime: "text/plain", locator_key: "notes.txt")

      first = page(limit: 2)
      second = page(limit: 2, after: first.dig("data", "feeds", "nextCursor"))
      oldest_first = page(limit: 4, order: "oldest")

      assert_equal [ newest.id, middle.id ], ids(first)
      assert_equal [ undated.id, old.id ], ids(second)
      assert_not second.dig("data", "feeds", "hasMore")
      assert_equal [ old.id, undated.id, middle.id, newest.id ], ids(oldest_first)
    end
  end

  private

    def page(limit:, after: nil, order: nil)
      grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SCOPES.join(" ")))
      XixoSchema.execute(<<~GRAPHQL, variables: { "after" => after, "order" => order, "limit" => limit },
        query($after: ID, $order: String, $limit: Int) {
          feeds(slice: { kind: "email" }, after: $after, order: $order, limit: $limit) { hasMore nextCursor nodes { id } }
        }
      GRAPHQL
                         context: { tenant: @tenant, tenant_id: @tenant.id, grant: grant })
    end

    def ids(result)
      assert_nil result["errors"]
      result.dig("data", "feeds", "nodes").map { |node| node["id"].to_i }
    end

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
