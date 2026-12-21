require "test_helper"

class PlaysTest < ActionDispatch::IntegrationTest
  RECORD = <<~GQL.freeze
    mutation($key: ID!, $feedId: ID, $episodeId: ID, $startedAt: ISO8601DateTime!, $seconds: Float!, $length: Float, $finished: Boolean) {
      recordPlay(input: { key: $key, feedId: $feedId, episodeId: $episodeId, startedAt: $startedAt, seconds: $seconds, length: $length, finished: $finished }) { counted }
    }
  GQL
  LISTENING = "query($days: Int) { listening(days: $days) { days plays seconds added recent { seconds finished feed { id } } mostPlayed { plays feed { id } } } }".freeze
  CLEAR = "mutation { clearPlays(input: {}) { cleared } }".freeze
  USAGE = "{ usage { plays secondsPlayed added } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "plays-#{SecureRandom.hex(4)}", name: "Plays")
    connect!(@tenant)
    Tenant.switch(@tenant) do
      @song = create_feed(mime: "audio/mpeg", locator_key: "music/one.mp3")
      @other = create_feed(mime: "audio/mpeg", locator_key: "music/two.mp3")
    end
  end

  test "a song heard for half its length or four minutes counts once, and a skip does not" do
    assert played("play-one-0001", @song, seconds: 200, length: 200, finished: true)
    assert played("play-one-0001", @song, seconds: 200, length: 200, finished: true)
    assert played("play-two-0002", @song, seconds: 100, length: 200)
    assert played("play-three-03", @other, seconds: 250, length: 3600)
    assert_not played("play-skip-004", @other, seconds: 20, length: 200)
    assert_not played("play-none-005", @other, seconds: 0, length: 200)
    assert_not played("play-drag-006", @other, seconds: 5, length: 200, finished: true)

    heard = listening
    assert_equal [ 3, 550.0 ], heard.values_at("plays", "seconds")
    assert_equal [ [ 2, @song.id.to_s ], [ 1, @other.id.to_s ] ], heard["mostPlayed"].map { |row| [ row["plays"], row.dig("feed", "id") ] }
    assert_equal 3, heard["recent"].size
    assert_equal 2, heard["added"]
  end

  test "one person cannot read another person's plays, and an administrator sees only totals" do
    played("play-mine-0001", @song, seconds: 200, length: 200, finished: true)
    played("play-theirs-01", @other, seconds: 300, length: 300, finished: true, as: bearer(subject: "someone-else"))

    assert_equal [ @song.id.to_s ], listening["recent"].map { |row| row.dig("feed", "id") }
    assert_equal [ @other.id.to_s ], listening(as: bearer(subject: "someone-else"))["recent"].map { |row| row.dig("feed", "id") }

    totals = execute(USAGE).dig("data", "usage")
    assert_equal [ 2, 500 ], totals.values_at("plays", "secondsPlayed")
    assert_not_includes Types::UsageType.fields.keys, "recent"
  end

  test "a person clears their own plays and nobody else's" do
    played("play-mine-0001", @song, seconds: 200, length: 200, finished: true)
    played("play-theirs-01", @other, seconds: 300, length: 300, finished: true, as: bearer(subject: "someone-else"))

    assert_equal 1, execute(CLEAR).dig("data", "clearPlays", "cleared")
    assert_equal 0, listening["plays"]
    assert_equal 1, listening(as: bearer(subject: "someone-else"))["plays"]
  end

  test "a play needs one thing played and a key the player made" do
    said = execute(RECORD, variables: { key: "x", feedId: @song.id, startedAt: Time.current.iso8601, seconds: 300, finished: true })
    assert_equal "The key must be 8 to 64 letters, digits, or dashes.", said["errors"].sole["message"]

    said = execute(RECORD, variables: { key: "play-both-0001", startedAt: Time.current.iso8601, seconds: 300, finished: true })
    assert_equal "Name one song, file, or episode.", said["errors"].sole["message"]
  end

  private

    def played(key, feed, seconds:, length:, finished: false, as: bearer)
      said = execute(RECORD, variables: { key: key, feedId: feed.id, startedAt: 5.minutes.ago.iso8601, seconds: seconds,
                                          length: length, finished: finished }, as: as)
      said.dig("data", "recordPlay", "counted").then { |counted| counted.nil? ? flunk(said.to_json) : counted }
    end

    def listening(as: bearer)
      execute(LISTENING, variables: { days: 7 }, as: as).dig("data", "listening")
    end

    def execute(query, variables: {}, as: bearer)
      post "/graphql", params: { query: query, variables: variables }.to_json,
                       headers: host.merge(as, "CONTENT_TYPE" => "application/json")
      response.parsed_body
    end

    def bearer(subject: "owner")
      token = issuer.mint(subdomain: @tenant.subdomain, subject: subject, scopes: Grant::SCOPES,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      { "Authorization" => "Bearer #{token}" }
    end

    def host = { "HOST" => "#{@tenant.subdomain}.xixo.test" }
end
