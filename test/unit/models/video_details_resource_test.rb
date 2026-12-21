require "test_helper"

class VideoDetailsResourceTest < ActiveSupport::TestCase
  def self.claim(id) = { mainsnak: { datavalue: { value: { id: id } } } }

  SHOWS = [
    { score: 0.9, show: { id: 526, name: "The Office", premiered: "2005-03-24", weight: 99, network: { country: { code: "US" } } } },
    { score: 0.9, show: { id: 1292, name: "The Office", premiered: "2001-07-09", weight: 93, network: { country: { code: "GB" } } } },
    { score: 0.8, show: { id: 57168, name: "The Office", premiered: "1995-03-11", weight: 66, network: { country: { code: "US" } } } },
    { score: 0.5, show: { id: 39299, name: "The Singing Office", premiered: "2008-06-29", weight: 57 } }
  ].freeze

  SHOW = {
    id: 526, name: "The Office", premiered: "2005-03-24", genres: [ "Comedy" ], runtime: 30,
    summary: "<p>A <b>mockumentary</b> about an office.</p>", image: { original: "https://static.tvmaze.com/office.jpg" },
    _embedded: {
      episodes: [ { season: 2, number: 3, name: "Office Olympics", airdate: "2005-10-04", summary: "<p>Games.</p>" },
                  { season: 2, number: nil, name: "Special" } ],
      cast: [ { person: { name: "Steve Carell" }, character: { name: "Michael Scott" } } ]
    }
  }.freeze

  FILM = {
    id: "Q25188", labels: { en: { value: "Inception" } }, sitelinks: { enwiki: { title: "Inception" } },
    claims: {
      P31: [ claim("Q11424") ], P577: [ { mainsnak: { datavalue: { value: { time: "+2010-07-16T00:00:00Z" } } } } ],
      P57: [ claim("Q25191") ], P161: [ claim("Q38111") ], P136: [ claim("Q1200678") ],
      P2047: [ { mainsnak: { datavalue: { value: { amount: "+148", unit: "http://www.wikidata.org/entity/Q7727" } } } } ]
    }
  }.freeze

  setup do
    Resource::VideoDetails.spacing = 0
    @tenant = Tenant.create!(subdomain: "vd-#{SecureRandom.hex(4)}", name: "Videos")

    stub_request(:get, %r{\Ahttps://api\.tvmaze\.com/search/shows\?}).to_return(json(SHOWS))
    stub_request(:get, %r{\Ahttps://api\.tvmaze\.com/shows/526\?}).to_return(json(SHOW))
    stub_request(:get, "https://static.tvmaze.com/office.jpg").to_return(status: 200, headers: { "Content-Type" => "image/jpeg" }, body: "JPEG")
    stub_request(:get, %r{wikidata\.org/w/api\.php\?action=wbsearchentities}).to_return(json(search: [ { id: "Q25188" }, { id: "Q1" } ]))
    stub_request(:get, %r{wikidata\.org/w/api\.php}).with(query: hash_including(action: "wbgetentities", ids: "Q25188|Q1"))
      .to_return(json(entities: { Q25188: FILM, Q1: { id: "Q1", labels: { en: { value: "Inception" } }, claims: {} } }))
    stub_request(:get, %r{wikidata\.org/w/api\.php}).with(query: hash_including(action: "wbgetentities", ids: "Q38111|Q25191|Q1200678"))
      .to_return(json(entities: { Q38111: { labels: { en: { value: "Leonardo DiCaprio" } } },
                                  Q25191: { labels: { mul: { value: "Christopher Nolan" } } },
                                  Q1200678: { labels: { en: { value: "heist film" } } } }))
    stub_request(:get, "https://en.wikipedia.org/api/rest_v1/page/summary/Inception")
      .to_return(json(type: "standard", extract: "A heist film.", originalimage: { source: "https://upload.wikimedia.org/inception.jpg" }))
    stub_request(:get, "https://upload.wikimedia.org/inception.jpg").to_return(status: 200, headers: { "Content-Type" => "image/png" }, body: "PNG")
  end

  teardown { Resource::VideoDetails.spacing = nil }

  test "a show is matched by name and country, with its episodes, cast, and poster" do
    found = Tenant.switch(@tenant) { lookup.show(name: "the office", country: "US") }

    assert_equal [ "tvmaze:526", "The Office", 2005, "A mockumentary about an office.", [ "Comedy" ], 30 ],
                 found.values_at(:id, :title, :year, :summary, :genres, :runtime)
    assert_equal [ { "season" => 2, "number" => 3, "title" => "Office Olympics", "aired" => "2005-10-04", "summary" => "Games." } ],
                 found[:episodes]
    assert_equal [ { "name" => "Steve Carell", "as" => "Michael Scott" } ], found[:cast]
    assert_equal({ type: "image/jpeg", body: "JPEG" }, found[:poster])
  end

  test "two shows with the same name and no clear favorite are not guessed" do
    assert_nil Resource::VideoDetails.picked_show(SHOWS.as_json, name: "The Office")
    assert_equal 1292, Resource::VideoDetails.picked_show(SHOWS.as_json, name: "The Office", country: "UK")["id"]
    assert_equal 526, Resource::VideoDetails.picked_show(SHOWS.as_json, name: "The Office", year: 2005)["id"]
  end

  test "a movie is matched by title and year, and its people and genres are named" do
    found = Tenant.switch(@tenant) { lookup.movie(title: "Inception", year: 2010) }

    assert_equal [ "wikidata:Q25188", "Inception", 2010, "A heist film.", 148 ], found.values_at(:id, :title, :year, :summary, :runtime)
    assert_equal [ [ { "name" => "Leonardo DiCaprio" } ], [ "Christopher Nolan" ], [ "heist" ] ], found.values_at(:cast, :directors, :genres)
    assert_equal({ type: "image/png", body: "PNG" }, found[:poster])
  end

  test "a movie from another year is not taken, and posters can be turned off" do
    stub_request(:get, %r{wikidata\.org/w/api\.php}).with(query: hash_including(action: "query")).to_return(json(query: { search: [] }))

    assert_nil Tenant.switch(@tenant) { lookup.movie(title: "Inception", year: 1990) }

    found = Tenant.switch(@tenant) { lookup(posters: "false").movie(title: "Inception", year: 2010) }
    assert_nil found[:poster]
    assert_not_requested :get, "https://upload.wikimedia.org/inception.jpg"
  end

  test "a poster from any other host is never fetched" do
    stub_request(:get, %r{\Ahttps://api\.tvmaze\.com/shows/526\?})
      .to_return(json(SHOW.merge(image: { original: "https://example.com/office.jpg" })))

    assert_nil Tenant.switch(@tenant) { lookup.show(name: "The Office", country: "US") }[:poster]
    assert_not_requested :get, "https://example.com/office.jpg"
  end

  test "found details reach the files and their search text, and a show is asked about once" do
    Tenant.switch(@tenant) do
      first = episode("TV/The Office (US)/Season 2/S02E03.mkv")
      episode("TV/The Office (US)/Season 2/S02E04.mkv")
      lookup

      LookUpVideosJob.perform_now

      assert_requested :get, %r{api\.tvmaze\.com/shows/526\?}, times: 1
      video = first.reload.video
      assert_equal [ "Office Olympics", true ], [ video.episode_named, video.detail.found? ]
      assert_includes video.said, "Starring Steve Carell"
      assert_empty VideoDetail.wanted
    end
  end

  test "a show that matched nothing is put off, and one whose lookup fails is asked about again sooner" do
    Tenant.switch(@tenant) do
      episode("TV/Nothing Like It/S01E01.mkv")
      stub_request(:get, %r{api\.tvmaze\.com/search/shows\?q=Nothing}).to_return(json([]))
      lookup

      LookUpVideosJob.perform_now
      held = VideoDetail.sole
      assert_not held.found?
      assert_empty VideoDetail.wanted

      stub_request(:get, %r{api\.tvmaze\.com/search/shows\?q=Nothing}).to_return(status: 500)
      held.update!(looked_at: 31.days.ago)
      LookUpVideosJob.perform_now
      assert_in_delta (VideoDetail::RETRY_AFTER - VideoDetail::RETRY_FAILED_AFTER).ago, held.reload.looked_at, 60
    end
  end

  private
    def lookup(**details)
      Resource::VideoDetails.create!(key: "video-#{SecureRandom.hex(3)}", name: "Videos", details: { "provider" => "open" }.merge(details))
    end

    def json(body)
      { status: 200, headers: { "Content-Type" => "application/json" }, body: body.to_json }
    end

    def episode(path)
      feed = Feed.create!(type: Feed::FILE, key: path, title: path)
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("probe", { "result" => { "streams" => [ { "type" => "video", "codec" => "h264" } ], "duration" => 1300 } })
      analysis.finished!
      feed
    end
end
