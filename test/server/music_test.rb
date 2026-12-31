require "test_helper"

class MusicTest < ActionDispatch::IntegrationTest
  ALBUMS = "{ albums { key title artist year trackCount cover { id } } }".freeze

  ALBUM = <<~GQL.freeze
    query($key: ID!) {
      album(key: $key) { title tracks { title number albumKey feed { id track { title } } } }
    }
  GQL

  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "albums-#{SecureRandom.hex(4)}", name: "Albums")

    Tenant.switch(@tenant) do
      @second = song("b.flac", "title" => "Freddie Freeloader", "track" => "2")
      @first = song("a.flac", "title" => "So What", "track" => "1", "date" => "1959")
    end

    connect!(@tenant)
  end

  test "albums are listed, and an album gives its tracks in order" do
    listed = execute(ALBUMS).dig("data", "albums")

    assert_equal [ [ "Kind of Blue", "Miles Davis", 1959, 2 ] ],
                 listed.map { |album| album.values_at("title", "artist", "year", "trackCount") }
    assert_includes [ @first.id.to_s, @second.id.to_s ], listed.first.dig("cover", "id")

    album = execute(ALBUM, variables: { key: listed.first["key"] }).dig("data", "album")

    assert_equal [ [ "So What", 1 ], [ "Freddie Freeloader", 2 ] ], album["tracks"].map { |track| track.values_at("title", "number") }
    assert_equal [ listed.first["key"] ], album["tracks"].map { |track| track["albumKey"] }.uniq
    assert_equal "So What", album["tracks"].first.dig("feed", "track", "title")
  end

  test "an album says when it was added, and when the person signed in last played it" do
    seen = execute("{ albums { addedAt playedAt } }").dig("data", "albums", 0)

    assert_not_nil seen["addedAt"]
    assert_nil seen["playedAt"]

    record = "mutation($feedId: ID, $startedAt: ISO8601DateTime!) { recordPlay(input: { key: \"play-album-0001\", " \
             "feedId: $feedId, startedAt: $startedAt, seconds: 300, length: 400, finished: true }) { counted } }"
    execute(record, variables: { feedId: @second.id.to_s, startedAt: 5.minutes.ago.iso8601 })

    assert_not_nil execute("{ albums { playedAt } }").dig("data", "albums", 0, "playedAt")
  end

  test "a found cover is served to a signed-in reader and to nobody else" do
    key = Tenant.switch(@tenant) do
      held = Album.heard_by(nil).first.key
      AlbumDetail.create!(album_key: held, source: "musicbrainz", source_id: "x", looked_at: Time.current,
                          cover: "JPEG", cover_type: "image/jpeg")
      held
    end

    art = execute("{ albums { artUrl } }").dig("data", "albums", 0, "artUrl")
    assert_match %r{\A/albums/#{key}/cover}, art

    get art, headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }.merge(bearer)
    assert_response :success
    assert_equal [ "JPEG", "image/jpeg", "nosniff" ], [ response.body, response.media_type, response.headers["X-Content-Type-Options"] ]

    get art, headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }
    assert_response :unauthorized

    get "/albums/missing/cover", headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }.merge(bearer)
    assert_response :not_found
  end

  test "tracks are found by words from their title, artist, or album, and a pattern character is only a character" do
    found = ->(said) { execute("query($q: String!) { tracks(query: $q) { title } }", variables: { q: said }).dig("data", "tracks").pluck("title") }

    assert_equal [ "So What" ], found.call("what")
    assert_equal [ "So What", "Freddie Freeloader" ], found.call("miles blue")
    assert_equal [ "Freddie Freeloader" ], found.call("davis freddie")
    assert_empty found.call("%")
    assert_empty found.call("   ")
    assert_empty found.call("coltrane")
  end

  test "an album key that matches nothing gives nothing" do
    assert_nil execute(ALBUM, variables: { key: "missing" }).dig("data", "album")
  end

  private
    def execute(query, variables: nil)
      post "/graphql",
           params: { query: query, variables: variables&.to_json }.compact,
           headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }.merge(bearer)

      response.parsed_body
    end

    def bearer
      token = issuer.mint(
        subdomain: @tenant.subdomain, scopes: Grant::SCOPES,
        audience: "http://#{@tenant.subdomain}.xixo.test/mcp"
      )

      { "Authorization" => "Bearer #{token}" }
    end

    def song(key, tags)
      feed = Feed.create!(type: Feed::FILE, key: key, title: key)
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("probe", { "result" => { "streams" => [ { "type" => "audio" } ], "artist" => "Miles Davis",
                                                    "album" => "Kind of Blue" }.merge(tags) })
      analysis.finished!
      feed
    end
end
