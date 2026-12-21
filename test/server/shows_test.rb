require "test_helper"

class ShowsTest < ActionDispatch::IntegrationTest
  SHOWS = "query($kind: String!) { shows(kind: $kind) { key kind title year count found posterUrl feed { id } } }".freeze

  SHOWN = <<~GQL.freeze
    query($key: ID!) {
      shown(key: $key) { title summary cast { name as } episodes { season episode title aired feed { id } } }
    }
  GQL

  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "shows-#{SecureRandom.hex(4)}", name: "Shows")

    Tenant.switch(@tenant) do
      @second = video("TV/The Office (US)/Season 2/S02E04 - The Fire.mkv", 1300)
      @first = video("TV/The Office (US)/Season 2/S02E03 - Office Olympics.mkv", 1300)
      @movie = video("Movies/Inception (2010).mkv", 8880)
      @hidden = video("Movies/Heat (1995).mkv", 9000)
      @hidden.update_columns(readers: [ "someone-else" ])
    end

    connect!(@tenant)
  end

  test "movies and shows are listed apart, and a show gives its episodes in order" do
    movies = execute(SHOWS, variables: { kind: "movie" }).dig("data", "shows")
    assert_equal [ [ "Inception", 2010, 1, false, @movie.id.to_s ] ],
                 movies.map { |held| [ *held.values_at("title", "year", "count", "found"), held.dig("feed", "id") ] }

    shows = execute(SHOWS, variables: { kind: "episode" }).dig("data", "shows")
    assert_equal [ [ "The Office", 2 ] ], shows.map { |held| held.values_at("title", "count") }

    shown = execute(SHOWN, variables: { key: shows.first["key"] }).dig("data", "shown")
    assert_equal [ [ 2, 3, "Office Olympics", @first.id.to_s ], [ 2, 4, "The Fire", @second.id.to_s ] ],
                 shown["episodes"].map { |held| [ *held.values_at("season", "episode", "title"), held.dig("feed", "id") ] }
  end

  test "found details replace what the names say, and the poster goes only to a reader" do
    key = Tenant.switch(@tenant) do
      held = @first.video.detail_key
      VideoDetail.create!(key: held, kind: "episode", source: "open", source_id: "tvmaze:526", title: "The Office", year: 2005,
                          summary: "An office.", cast: [ { "name" => "Steve Carell", "as" => "Michael Scott" } ],
                          episodes: [ { "season" => 2, "number" => 3, "title" => "Olympics", "aired" => "2005-10-04" } ],
                          poster: "JPEG", poster_type: "image/jpeg", looked_at: Time.current)
      held
    end

    shows = execute(SHOWS, variables: { kind: "episode" }).dig("data", "shows")
    assert_equal [ "The Office", 2005, true ], shows.first.values_at("title", "year", "found")
    assert_match %r{\A/videos/#{key}/poster}, shows.first["posterUrl"]

    shown = execute(SHOWN, variables: { key: key }).dig("data", "shown")
    assert_equal [ { "name" => "Steve Carell", "as" => "Michael Scott" } ], shown["cast"]
    assert_equal [ [ "Olympics", "2005-10-04" ], [ "The Fire", nil ] ], shown["episodes"].map { |held| held.values_at("title", "aired") }

    host = { "HOST" => "#{@tenant.subdomain}.xixo.test" }
    get shows.first["posterUrl"], headers: host.merge(bearer)
    assert_response :success
    assert_equal [ "JPEG", "image/jpeg" ], [ response.body, response.media_type ]

    get shows.first["posterUrl"], headers: host
    assert_response :unauthorized
  end

  test "a found movie's page lists its file under the movie's title" do
    key = Tenant.switch(@tenant) do
      held = @movie.video.detail_key
      VideoDetail.create!(key: held, kind: "movie", source: "open", source_id: "wikidata:Q25188", title: "Inception",
                          year: 2010, looked_at: Time.current)
      held
    end

    shown = execute(SHOWN, variables: { key: key }).dig("data", "shown")
    assert_equal [ [ "Inception", @movie.id.to_s ] ], shown["episodes"].map { |held| [ held["title"], held.dig("feed", "id") ] }
  end

  test "a movie only someone else can see is not listed, and its poster is not served" do
    key = Tenant.switch(@tenant) do
      held = @hidden.video.detail_key
      VideoDetail.create!(key: held, kind: "movie", source: "open", source_id: "wikidata:Q1", title: "Heat",
                          poster: "JPEG", poster_type: "image/jpeg", looked_at: Time.current)
      held
    end

    assert_not_includes execute(SHOWS, variables: { kind: "movie" }).dig("data", "shows").pluck("title"), "Heat"
    assert_nil execute(SHOWN, variables: { key: key }).dig("data", "shown")

    get "/videos/#{key}/poster", headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }.merge(bearer)
    assert_response :not_found
  end

  test "a kind that is neither movie nor episode is refused" do
    assert_equal "kind must be movie or episode", execute(SHOWS, variables: { kind: "song" }).dig("errors", 0, "message")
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

    def video(path, seconds)
      feed = Feed.create!(type: Feed::FILE, key: path, title: path)
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("probe", { "result" => { "streams" => [ { "type" => "video", "codec" => "h264" } ], "duration" => seconds } })
      analysis.finished!
      feed
    end
end
