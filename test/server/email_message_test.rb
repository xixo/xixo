require "test_helper"

class EmailMessageTest < ActionDispatch::IntegrationTest
  READ = "query($id: ID!, $remote: Boolean) { feed(id: $id) { message(remoteImages: $remote) { html remoteImages } } }".freeze
  SOURCE = <<~EML.freeze
    From: Ada <ada@example.com>
    To: me@example.com
    Subject: Hello
    Content-Type: text/html; charset=UTF-8

    <p>Hi</p><img src="https://track.example/open.gif"><script>steal()</script>
  EML

  setup do
    @tenant = Tenant.create!(subdomain: "mail-#{SecureRandom.hex(4)}", name: "Mail")
    connect!(@tenant)
    Tenant.switch(@tenant) do
      @email = create_feed(mime: "message/rfc822", locator_key: "INBOX/1.eml")
      @note = create_feed(mime: "text/plain", locator_key: "notes/a.txt")
    end
    @source = EmailReading.method(:source)
    EmailReading.define_singleton_method(:source) { |_feed, _grant| SOURCE }
  end

  teardown do
    original = @source
    EmailReading.define_singleton_method(:source) { |feed, grant| original.call(feed, grant) }
  end

  test "an email reads without its scripts and without remote images until asked" do
    blocked = opened(@email)
    allowed = opened(@email, remote: true)

    assert_includes blocked["html"], "<p>Hi</p>"
    assert_not_includes blocked["html"], "steal()"
    assert_not_includes blocked["html"], "track.example"
    assert_equal 1, blocked["remoteImages"]
    assert_includes allowed["html"], "https://track.example/open.gif"
  end

  test "anything that is not an email has no message" do
    assert_nil opened(@note)
  end

  test "a mailbox that does not answer is said plainly" do
    EmailReading.define_singleton_method(:source) { |_feed, _grant| raise EmailReading::Unreadable, "This email cannot be read right now. Its mailbox did not answer." }

    said = execute(READ, variables: { id: @email.id })
    assert_equal "This email cannot be read right now. Its mailbox did not answer.", said["errors"].sole["message"]
  end

  private

    def opened(feed, remote: false)
      said = execute(READ, variables: { id: feed.id, remote: remote })
      flunk(said.to_json) if said["errors"]
      said.dig("data", "feed", "message")
    end

    def execute(query, variables: {})
      post "/graphql", params: { query: query, variables: variables }.to_json, headers: host.merge(bearer, "CONTENT_TYPE" => "application/json")
      response.parsed_body
    end

    def bearer
      token = issuer.mint(subdomain: @tenant.subdomain, subject: "owner", scopes: Grant::SCOPES,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      { "Authorization" => "Bearer #{token}" }
    end

    def host = { "HOST" => "#{@tenant.subdomain}.xixo.test" }
end
