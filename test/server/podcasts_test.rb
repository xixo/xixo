require "test_helper"
require_relative "../support/fake_feed_server"

class PodcastsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SHOWS = "{ podcasts { id title author description website following error artUrl latestAt episodeCount } }".freeze
  SHOW = <<~GQL.freeze
    query($id: ID!, $saved: Boolean) {
      podcast(id: $id) { title episodes(saved: $saved) { id title description state seconds place finished feedId playUrl audio { contentUrl contentType } } }
    }
  GQL
  FOLLOW = "mutation($address: String!) { followPodcast(input: { address: $address }) { podcast { id title following } } }".freeze
  FIND = "query($term: String!) { foundPodcasts(term: $term) { title author address artUrl podcastId } }".freeze
  TOP = "query($country: String!, $category: ID) { topPodcasts(country: $country, category: $category) { title address podcastId } }".freeze
  OPEN = "mutation($address: String!) { openPodcast(input: { address: $address }) { podcast { id following } } }".freeze
  UNFOLLOW = "mutation($id: ID!) { unfollowPodcast(input: { id: $id }) { podcast { id following } } }".freeze
  NEXT = "mutation($id: ID!) { playNext(input: { id: $id }) { episode { id } } }".freeze
  SAVE = "mutation($id: ID!) { saveEpisode(input: { id: $id }) { episode { state } } }".freeze
  KEEP = <<~GQL.freeze
    mutation($id: ID!, $seconds: Float!, $finished: Boolean) {
      keepPlace(input: { episodeId: $id, seconds: $seconds, finished: $finished }) { episode { place finished } }
    }
  GQL

  setup do
    SearchIndex.reset!
    ENV["XIXO_ALLOW_PRIVATE_FETCH"] = "1"
    WebMock.disable!

    @web = FakeFeedServer.current
    @web.reset!
    @tenant = Tenant.create!(subdomain: "casts-#{SecureRandom.hex(4)}", name: "Casts")
    Tenant.switch(@tenant) do
      @storage = Resource::S3.create!(key: "home", default_storage: true, details: { "endpoint" => FakeS3::ENDPOINT, "bucket" => "home" },
                                      credentials: { "access_key_id" => "k", "secret_access_key" => "s" })
    end
    connect!(@tenant)
  end

  teardown do
    WebMock.enable!
    ENV.delete("XIXO_ALLOW_PRIVATE_FETCH")
  end

  test "a show is followed, its older episodes are listed, and nothing is downloaded until someone asks" do
    id = follow!(publish(item("one", days: 20), item("two", days: 3, title: "Two &amp; more")))

    listed = execute(SHOWS).dig("data", "podcasts").sole
    assert_equal [ "Tea Time", "Ana Leaf", "All about tea.", "https://tea.example/", true, 2 ],
                 listed.values_at("title", "author", "description", "website", "following", "episodeCount")

    episodes = episodes_of(id)
    assert_equal [ "Two & more", "Episode one" ], episodes.pluck("title")
    assert_equal %w[listed listed], episodes.pluck("state")
    assert_equal 3723.0, episodes.first["seconds"]
    assert_equal "Notes here\nwith a link", episodes.first["description"]
    assert_no_enqueued_jobs only: SaveEpisodeJob
  end

  test "an episode is saved to storage, plays from there, and is never filed as music" do
    id = follow!(publish(item("one")))
    episode = episodes_of(id).sole

    perform_enqueued_jobs(only: SaveEpisodeJob) do
      assert_equal "saving", execute(SAVE, variables: { id: episode["id"] }).dig("data", "saveEpisode", "episode", "state")
    end

    saved = episodes_of(id).sole
    assert_equal "saved", saved["state"]
    assert_equal "audio/mpeg", saved.dig("audio", "contentType")

    get saved.dig("audio", "contentUrl"), headers: host.merge(bearer)
    assert_equal "sound of one", response.body

    Tenant.switch(@tenant) { Podcast.sole.update_columns(art_at: Time.utc(2026, 1, 2)) }
    filed = execute("query($id: ID!) { feed(id: $id) { thumbnailUrl episode { id title podcast { title } } } }", variables: { id: saved["feedId"] })
    assert_equal({ "id" => episode["id"], "title" => "Episode one", "podcast" => { "title" => "Tea Time" } }, filed.dig("data", "feed", "episode"))
    assert_equal "/podcasts/#{id}/cover?v=#{Time.utc(2026, 1, 2).to_i}", filed.dig("data", "feed", "thumbnailUrl")

    Tenant.switch(@tenant) do
      feed = Feed.find(saved["feedId"])
      assert_match %r{\APodcasts/tea-time/\d{4}-\d\d-\d\d-episode-one-\d+\.mp3\z}, feed.locator_key
      assert_not_includes feed.locator.to_json, @web.origin

      feed.analyses.last.write_step!("probe", { "result" => { "album" => "Tea Time", "artist" => "Ana", "streams" => [ { "type" => "audio" } ] } })
      assert_nil Track.file!(feed, feed.analyses.last)
    end
  end

  test "an episode waits to be played while storage is out of reach" do
    Tenant.switch(@tenant) { @storage.update!(details: @storage.details.merge("endpoint" => "http://127.0.0.1:1")) }
    id = follow!(publish(item("one")))
    perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }

    held = episodes_of(id).sole
    assert_equal [ "saving", nil ], held.values_at("state", "audio")
  end

  test "a check saves what came out since, once, and leaves a late arrival from long ago alone" do
    id = follow!(publish(item("one", days: 20)))
    publish(item("one", days: 20), item("two"), item("ancient", days: 900))

    perform_enqueued_jobs(only: [ CheckPodcastJob, SaveEpisodeJob ]) do
      Tenant.switch(@tenant) { Podcast.update_all(next_check_at: 1.minute.ago) }
      CheckPodcastsJob.perform_now
      Tenant.switch(@tenant) { Podcast.sole.check! }
    end

    assert_equal({ "Episode two" => "saved", "Episode one" => "listed", "Episode ancient" => "listed" },
                 episodes_of(id).to_h { |held| held.values_at("title", "state") })
    assert_equal [ "Episode two" ], episodes_of(id, saved: true).pluck("title")
    Tenant.switch(@tenant) { assert_operator Podcast.sole.next_check_at, :>, 50.minutes.from_now }
  end

  test "a page leads to the feed it links to, and a page without one is refused" do
    feed = publish(item("one"))
    page = @web.serve_body("/show", %(<!doctype html><html><head><link rel="alternate" type="application/rss+xml" href="#{feed}"></head></html>), content_type: "text/html")
    assert follow!(page)

    bare = @web.serve_body("/bare", "<html><body>hello</body></html>", content_type: "text/html")
    assert_match(/does not link to a podcast feed/, refusal(bare))
    assert_match(/not a podcast feed/, refusal(@web.serve_body("/news.xml", @web.rss([ { title: "a", id: "1" } ]))))
    assert_match(/not a podcast feed/, refusal(@web.serve_body("/junk", "hello")))
    assert_equal "The address answered with error 404.", refusal(@web.url_for("/gone?token=secret"))
    assert_match(/not a web address/, refusal("hello there"))
  end

  test "a private address is refused" do
    ENV.delete("XIXO_ALLOW_PRIVATE_FETCH")
    assert_equal "That address is not a public one.", refusal(publish(item("one")))
  end

  test "the address of a show stays out of the logs" do
    heard = StringIO.new
    ear = ActiveSupport::Logger.new(heard)
    Rails.logger.broadcast_to(ear)
    address = @web.serve_redirect("/mine?key=only-mine", publish(item("one"), art: @web.url_for("/cover-of-mine.png")))

    perform_enqueued_jobs(only: DressPodcastJob) { follow!(address) }

    assert_match(/FILTERED/, heard.string)
    assert_no_match(/only-mine/, heard.string)
    assert_no_match(/Arguments.*cover-of-mine|with arguments.*cover-of-mine/i, heard.string)
  ensure
    Rails.logger.stop_broadcasting_to(ear)
  end

  test "an Apple Podcasts link leads to the feed Apple names" do
    feed = publish(item("one"))
    asked = []
    real = Download.method(:of)
    Download.define_singleton_method(:of) do |url, **given|
      next real.call(url, **given) unless url.include?("apple.com")

      asked << url
      Download::Got.new(url: url, final_url: url, filename: "x", content_type: "text/javascript", bytes: { results: [ { feedUrl: feed } ] }.to_json)
    end

    assert follow!("https://podcasts.apple.com/us/podcast/tea-time/id123456?i=99")
    assert_equal [ "https://itunes.apple.com/lookup?entity=podcast&id=123456" ], asked
  ensure
    Download.singleton_class.remove_method(:of)
    Download.define_singleton_method(:of, real)
  end

  test "a search lists shows to follow, marks the ones already here, and serves their covers" do
    feed = publish(item("one"))
    other = @web.url_for("/other.xml")
    cover = @web.serve_body("/art/600x600bb.jpg", "", content_type: "image/jpeg")
    @web.serve_body("/art/200x200bb.jpg", "a cover", content_type: "image/jpeg")
    asked = []
    listed = [ { collectionName: "Tea Time", artistName: "Ana Leaf", feedUrl: feed, artworkUrl600: cover },
               { collectionName: "Other", feedUrl: other }, { collectionName: "No feed" }, { feedUrl: other } ]

    answering(->(url) { url.include?("apple.com") && asked.push(url) && { results: listed }.to_json }) do
      id = follow!(feed)
      found = execute(FIND, variables: { term: "  tea   time #{@tenant.subdomain} " }).dig("data", "foundPodcasts")

      assert_equal [ [ "Tea Time", "Ana Leaf", feed, id ], [ "Other", nil, other, nil ] ],
                   found.map { |show| show.values_at("title", "author", "address", "podcastId") }
      assert_nil found.last["artUrl"]
      execute(FIND, variables: { term: "Tea time #{@tenant.subdomain}" })
      assert_equal 1, asked.size
      assert_includes asked.sole, "term=tea+time"

      get found.first["artUrl"], headers: host.merge(bearer)
      assert_equal [ 200, "image/jpeg", "a cover" ], [ response.status, response.media_type, response.body ]
      get found.first["artUrl"], headers: host
      assert_response :unauthorized
      get found.first["artUrl"].sub("found/", "found/x"), headers: host.merge(bearer)
      assert_response :not_found
    end
    assert_empty execute(FIND, variables: { term: " " }).dig("data", "foundPodcasts")
  end

  test "a search that gets no answer says so" do
    answering(->(url) { raise Download::Failed, "#{url} answered 403" if url.include?("apple.com") }) do
      said = execute(FIND, variables: { term: "quiet #{@tenant.subdomain}" })["errors"].sole["message"]
      assert_equal "Podcast search did not answer. Try again in a minute.", said
    end
  end

  test "top shows come in Apple's order, mark the ones already here, and are asked for once" do
    feed = publish(item("one"))
    other = @web.url_for("/other.xml")
    asked = []
    looked_up = [ { collectionId: 7, collectionName: "Other", feedUrl: other },
                  { collectionId: 5, collectionName: "Tea Time", artistName: "Ana Leaf", feedUrl: feed } ]
    country = "de"
    %w[de/ de/1318 us/].each { |key| Rails.cache.delete("podcast_directory/top/#{key}") }

    answering(lambda do |url|
      next unless url.include?("apple.com")

      asked.push(url)
      if url.include?("/lookup?") then { results: looked_up }.to_json
      elsif url.include?("genre=1318") then { feed: { entry: [ { id: { attributes: { "im:id": "7" } } } ] } }.to_json
      else { feed: { results: [ { id: "5" }, { id: "9" }, { id: "7" }, { id: "x" } ] } }.to_json
      end
    end) do
      id = follow!(feed)
      top = execute(TOP, variables: { country: country.upcase }).dig("data", "topPodcasts")
      assert_equal [ [ "Tea Time", feed, id ], [ "Other", other, nil ] ], top.map { |show| show.values_at("title", "address", "podcastId") }
      assert_includes asked.first, "/#{country}/podcasts/top/50/podcasts.json"
      assert_includes asked.second, "id=5%2C9%2C7"

      execute(TOP, variables: { country: country })
      assert_equal 2, asked.size

      inside = execute(TOP, variables: { country: country, category: "1318" }).dig("data", "topPodcasts")
      assert_equal [ "Other" ], inside.pluck("title")
      assert_includes asked.third, "/#{country}/rss/toppodcasts/limit=50/genre=1318/json"

      assert_empty execute(TOP, variables: { country: country, category: "99" }).dig("data", "topPodcasts")
      execute(TOP, variables: { country: "zz" })
      assert_includes asked[-2], "/us/podcasts/top/"
    end

    listed = execute("{ podcastCountries }").dig("data", "podcastCountries")
    assert_includes listed, "de"
    names = execute("{ podcastCategories { id name } }").dig("data", "podcastCategories")
    assert_includes names, { "id" => "1318", "name" => "Technology" }
    assert_equal names.pluck("name").sort, names.pluck("name")
  end

  test "a top list that comes back empty is not kept" do
    Rails.cache.delete("podcast_directory/top/fr/")
    answers = [ { feed: {} }.to_json, { feed: { results: [ { id: "5" } ] } }.to_json,
                { results: [ { collectionId: 5, collectionName: "Tea Time", feedUrl: @web.url_for("/feed.xml") } ] }.to_json ]

    answering(->(url) { answers.shift if url.include?("apple.com") }) do
      assert execute(TOP, variables: { country: "fr" })["errors"]
      assert_equal [ "Tea Time" ], execute(TOP, variables: { country: "fr" }).dig("data", "topPodcasts").pluck("title")
    end
  end

  test "top shows that get no answer say so, and the shows you follow still load" do
    follow!(publish(item("one")))

    answering(->(url) { raise Download::Failed, "#{url} answered 503" if url.include?("apple.com") }) do
      said = execute(TOP, variables: { country: "zz" })["errors"].sole["message"]
      assert_equal "The Apple Podcasts directory did not answer. Try again later.", said
      assert_equal 1, execute(SHOWS).dig("data", "podcasts").size
    end
  end

  test "a failed check says why without the address, and the next good one clears it" do
    id = follow!(publish(item("one")))
    @web.reset!
    Tenant.switch(@tenant) { Podcast.sole.check! }

    said = execute(SHOWS).dig("data", "podcasts").sole["error"]
    assert_equal "The address answered with error 404.", said
    assert_equal 1, episodes_of(id).size

    publish(item("one"))
    Tenant.switch(@tenant) { Podcast.sole.check! }
    assert_nil execute(SHOWS).dig("data", "podcasts").sole["error"]
  end

  test "audio that turns out to be a page is not kept" do
    id = follow!(publish(item("one")))
    @web.serve_body("/audio/one.mp3", "<html>", content_type: "text/html")

    perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }

    assert_equal "failed", episodes_of(id).sole["state"]
    Tenant.switch(@tenant) { assert_equal "The address answered with something that is not audio.", Episode.sole.error }
  end

  test "a download that is cut off is not kept as a whole episode" do
    cut = "HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\n%s\r\n\r\n%s"

    { "Content-Length: 1000" => "half", "Transfer-Encoding: chunked" => "4\r\nhalf\r\n" }.each do |header, body|
      id = follow!(publish(item("one")))
      @web.serve_raw("/audio/one.mp3", format(cut, header, body))
      perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }

      assert_equal "failed", episodes_of(id).sole["state"]
      Tenant.switch(@tenant) { assert_equal "The address did not answer.", Episode.sole.error }
    end
  end

  test "an address with a space or an accent is still an episode, and a new one without a date is saved" do
    id = follow!(publish(item("one")))
    undated = item("two").sub(%r{<pubDate>.*</pubDate>}, "").sub("/audio/two.mp3", "/audio/My é.mp3")
    @web.serve_body("/audio/My%20%C3%A9.mp3", "sound of two", content_type: "audio/mpeg")
    publish(item("one"), undated)

    perform_enqueued_jobs(only: SaveEpisodeJob) { Tenant.switch(@tenant) { Podcast.sole.check! } }
    assert_equal [ "Episode two" ], episodes_of(id, saved: true).pluck("title")
  end

  test "each person keeps their own place, and finishing starts it over" do
    id = follow!(publish(item("one")))
    episode = episodes_of(id).sole["id"]

    assert_equal({ "place" => 90.5, "finished" => false }, kept(episode, 90.5))
    assert_equal 90.5, episodes_of(id).sole["place"]
    assert_equal 0.0, episodes_of(id, as: bearer(subject: "someone-else")).sole["place"]
    assert_equal({ "place" => 0.0, "finished" => true }, kept(episode, 3000, finished: true))
    assert_equal({ "place" => 12.0, "finished" => false }, kept(episode, 12))
    Tenant.switch(@tenant) { assert_equal 1, Listen.count }
  end

  test "unfollowing removes a show with nothing saved, and keeps one with saved episodes" do
    id = follow!(publish(item("one")))
    assert_nil execute(UNFOLLOW, variables: { id: id }).dig("data", "unfollowPodcast", "podcast")

    id = follow!(publish(item("one")))
    perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }
    assert_equal false, execute(UNFOLLOW, variables: { id: id }).dig("data", "unfollowPodcast", "podcast", "following")

    again = execute("mutation($id: ID!) { followPodcast(input: { id: $id }) { podcast { id following } } }", variables: { id: id })
    assert_equal({ "id" => id, "following" => true }, again.dig("data", "followPodcast", "podcast"))
    assert_equal id, follow!(publish(item("one")))
  end

  test "an episode streams through xixo in parts before it is saved" do
    sound = Random.bytes(Episode::Stream::WINDOW + 5000)
    id = follow!(publish(item("one")))
    @web.serve_body("/real.mp3", sound, content_type: "audio/mpeg", ranges: true)
    @web.serve_redirect("/audio/one.mp3", @web.url_for("/real.mp3"))
    address = episodes_of(id).sole["playUrl"]

    get address, headers: host
    assert_response :unauthorized

    get address, headers: host.merge(bearer, "HTTP_RANGE" => "bytes=0-")
    assert_response :partial_content
    assert_equal "bytes 0-#{Episode::Stream::WINDOW - 1}/#{sound.bytesize}", response.headers["Content-Range"]
    assert_equal sound.byteslice(0, Episode::Stream::WINDOW), response.body.b
    assert_equal "audio/mpeg", response.media_type

    @web.serve_body("/audio/one.mp3", "", content_type: "text/html")
    get address, headers: host.merge(bearer, "HTTP_RANGE" => "bytes=#{Episode::Stream::WINDOW}-")
    assert_equal sound.byteslice(Episode::Stream::WINDOW..), response.body.b

    get address, headers: host.merge(bearer, "HTTP_RANGE" => "bytes=0-#{sound.bytesize - 1}")
    assert_equal "bytes 0-#{sound.bytesize - 1}/#{sound.bytesize}", response.headers["Content-Range"]
    assert_equal sound, response.body.b

    get address, headers: host.merge(bearer)
    assert_response :success
    assert_equal sound, response.body.b
    assert_not_includes Rails.cache.read("episode_stream/#{Tenant.switch(@tenant) { Episode.sole.then { |one| "#{one.id}/#{Podcast.digest(one.audio_url)}" } }}"), "real.mp3"
  end

  test "a speaker streams an episode that is not saved from its link" do
    id = follow!(publish(item("one")))
    @web.serve_body("/audio/one.mp3", "0123456789", content_type: "audio/mpeg", ranges: true)
    path = episodes_of(id).sole["playUrl"]
    link = execute("query($paths: [String!]!) { castLinks(paths: $paths) { url contentType } }", variables: { paths: [ path, "/episodes/999999/audio" ] }).dig("data", "castLinks").sole

    assert_equal "audio/mpeg", link["contentType"]
    get link["url"], headers: host.merge("HTTP_RANGE" => "bytes=2-5")
    assert_response :partial_content
    assert_equal "2345", response.body
  end

  test "a stream follows a file that moved, and refuses one that changed, a page, and a private address" do
    id = follow!(publish(item("one")))
    address = episodes_of(id).sole["playUrl"]
    ask = -> { get address, headers: host.merge(bearer, "HTTP_RANGE" => "bytes=0-99") }
    point = ->(path) { @web.serve_redirect("/audio/one.mp3", @web.url_for(path)) }

    @web.serve_body("/a.mp3", "a" * 5000, content_type: "audio/mpeg", ranges: true)
    point.call("/a.mp3")
    ask.call
    assert_equal "a" * 100, response.body

    @web.serve_raw("/a.mp3", "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n")
    @web.serve_body("/b.mp3", "b" * 5000, content_type: "audio/mpeg", ranges: true)
    point.call("/b.mp3")
    ask.call
    assert_equal "b" * 100, response.body

    @web.serve_body("/b.mp3", "c" * 6000, content_type: "audio/mpeg", ranges: true)
    ask.call
    assert_response :bad_gateway
    assert_nil response.headers["Content-Range"]
    assert_not_includes response.body, "127.0.0.1"

    Rails.cache.clear
    @web.serve_body("/b.mp3", "<html>", content_type: "text/html", ranges: true)
    ask.call
    assert_response :bad_gateway

    ENV.delete("XIXO_ALLOW_PRIVATE_FETCH")
    @web.serve_body("/b.mp3", "b" * 5000, content_type: "audio/mpeg", ranges: true)
    ask.call
    assert_response :bad_gateway
    assert_equal "That address is not a public one.", response.body
  end

  test "a show opens without being followed, and is forgotten when nobody comes back to it" do
    opened = execute(OPEN, variables: { address: publish(item("one")) }).dig("data", "openPodcast", "podcast")
    assert_equal false, opened["following"]
    assert_equal "/episodes/#{Tenant.switch(@tenant) { Episode.sole.id }}/audio", episodes_of(opened["id"]).sole["playUrl"]
    assert_empty execute(SHOWS).dig("data", "podcasts")

    CheckPodcastsJob.perform_now
    Tenant.switch(@tenant) { assert_equal 1, Podcast.count }

    travel 31.days
    CheckPodcastsJob.perform_now
    Tenant.switch(@tenant) { assert_equal 0, Podcast.count }
  end

  test "following an opened show keeps it, and its place" do
    address = publish(item("one"))
    id = execute(OPEN, variables: { address: address }).dig("data", "openPodcast", "podcast", "id")
    kept(episodes_of(id).sole["id"], 40)

    assert_equal id, follow!(address)
    assert_equal 40.0, episodes_of(id).sole["place"]
    assert_equal [ true ], execute(SHOWS).dig("data", "podcasts").pluck("following")
  end

  test "deleting the saved item lists the episode again" do
    id = follow!(publish(item("one")))
    perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }
    Tenant.switch(@tenant) { Episode.sole.feed.destroy! }

    assert_equal "listed", episodes_of(id).sole["state"]
  end

  test "a cover is drawn small and served to a signed-in reader only" do
    picture = File.binread(Rails.root.glob("test/fixtures/files/*.{png,jpg}").first)
    @web.serve_body("/cover.png", picture, content_type: "image/png")
    perform_enqueued_jobs(only: DressPodcastJob) { follow!(publish(item("one"), art: @web.url_for("/cover.png"))) }

    art = execute(SHOWS).dig("data", "podcasts").sole["artUrl"]
    get art, headers: host.merge(bearer)
    assert_response :success
    assert_equal "image/jpeg", response.media_type

    get art, headers: host
    assert_response :unauthorized
  end

  test "another tenant sees none of it" do
    follow!(publish(item("one")))
    other = Tenant.create!(subdomain: "other-#{SecureRandom.hex(4)}", name: "Other")

    Tenant.switch(other) { assert_equal [ 0, 0 ], [ Podcast.count, Episode.count ] }
  end

  test "a file from another app follows every show it lists, once" do
    feed = publish(item("one"))
    execute(OPEN, variables: { address: feed })
    opml = %(<?xml version="1.0"?><opml version="2.0"><body><outline text="feeds"><outline type="rss" text="Tea" xmlUrl="#{feed}"/>
              <outline type="rss" text="Gone" xmlUrl="#{@web.url_for('/gone.xml')}"/><outline text="Bad" xmlUrl="nope"/></outline></body></opml>)

    perform_enqueued_jobs(only: CheckPodcastJob) { assert_equal 2, import(opml).dig("data", "importPodcasts", "count") }

    shows = execute(SHOWS).dig("data", "podcasts").index_by { |show| show["title"] }
    assert_equal [ 1, nil ], shows["Tea Time"].values_at("episodeCount", "error")
    assert_equal "The address answered with error 404.", shows["Gone"]["error"]
    assert_equal 0, import(opml).dig("data", "importPodcasts", "count")
    assert_equal "That file does not list any shows. Choose an OPML file.", import("hello")["errors"].sole["message"]
  end

  test "what plays next is what was put there, what was started, then what is new" do
    id = follow!(publish(item("old", days: 40), item("late", days: 9), item("two", days: 2), item("one", days: 1), item("zero")))
    named = episodes_of(id).to_h { |held| held.values_at("title", "id") }
    assert_equal [ "Episode zero", "Episode one", "Episode two" ], up_next

    kept(named["Episode late"], 50)
    execute(NEXT, variables: { id: named["Episode old"] })
    assert_equal [ "Episode old", "Episode late", "Episode zero", "Episode one", "Episode two" ], up_next
    assert_equal [ "Episode zero", "Episode one", "Episode two" ], up_next(as: bearer(subject: "someone-else"))

    kept(named["Episode old"], 90)
    assert_equal "Episode old", up_next.first
    kept(named["Episode old"], 0, finished: true)
    kept(named["Episode zero"], 0, finished: true)
    assert_equal [ "Episode late", "Episode one", "Episode two" ], up_next
  end

  test "chapters come from the notes, and only when they read like chapters" do
    notes = "Hello\n(0:00) Welcome\n12:30 - Green tea\n1:02:03 Black tea"
    assert_equal [ [ 0.0, "Welcome" ], [ 750.0, "Green tea" ], [ 3723.0, "Black tea" ] ],
                 Episode::Published.noted(notes).map(&:values)
    assert_empty Episode::Published.noted("Join us at 7:30 tonight\n5:00 doors\n9:00 close")
    assert_empty Episode::Published.noted("0:00 Only\n3:00 Two")
  end

  test "a transcript and chapters the show publishes are read, searched, and replaced by what xixo hears" do
    vtt = "WEBVTT\n\n1\n00:00:01.000 --> 00:00:04.000\n<v Ana>Green tea goes\n\n00:00:04.000 --> 00:00:09.500\nbitter &amp; dark.\n\n00:01:00.000 --> 00:01:05.000\nBoil it less."
    chapters = { chapters: [ { startTime: 0, title: "Start" }, { startTime: 60, title: "Fix" }, { startTime: 70, title: "Hidden", toc: false } ] }
    more = %(<podcast:transcript url="#{@web.serve_body('/one.vtt', vtt, content_type: 'text/vtt')}" type="text/vtt"/>
             <podcast:chapters url="#{@web.serve_body('/one.json', chapters.to_json, content_type: 'application/json')}" type="application/json+chapters"/>)
    id = follow!(publish(item("one").sub("</item>", "#{more}</item>")))
    episode = episodes_of(id).sole["id"]

    perform_enqueued_jobs(only: ReadEpisodeJob) { kept(episode, 12) }

    held = detail(episode)
    assert_equal %w[Start Fix], held["chapters"].pluck("title")
    assert_equal [ [ 1.0, "Green tea goes bitter & dark." ], [ 60.0, "Boil it less." ] ], held["moments"].map { |one| one.values_at("at", "words") }
    assert_equal [ [ 60.0, "Episode one", "Tea Time" ] ], said("boiling").map { |one| [ one["at"], one.dig("episode", "title"), one.dig("episode", "podcast", "title") ] }
    assert_empty said("coffee")

    Tenant.switch(@tenant) { Episode.sole.heard!("[00:00:02] Green tea, as xixo heard it.\n[01:00:09] The end.") }
    assert_equal [ 2.0, 3609.0 ], detail(episode)["moments"].pluck("at")
    Tenant.switch(@tenant) do
      Episode::Reading.new(Episode.sole).call
      assert_equal 2, Episode.sole.moments.count
    end
  end

  test "a model finds the advertising and writes what an episode says" do
    id = follow!(publish(item("one")))
    text = [ "Welcome to the show.", "This is brought to you by Mugs. Use the code TEA.", "Mugs, at mugs dot example.", "Now, oolong." ]
           .each_with_index.map { |words, index| "[00:0#{index}:00] #{words}" }.join("\n")

    Tenant.switch(@tenant) do
      episode = Episode.sole
      episode.heard!(text)
      asked = []
      model = Object.new
      model.define_singleton_method(:summarize) do |prompt, **|
        asked << prompt
        next { "gist" => "Oolong, explained. Then the hosts …" } if prompt.include?("one minute")
        next { "lines" => [ [ 0, "show" ], [ 1, "ad" ], [ 2, "ad" ], [ 3, "show" ], [ 99, "ad" ] ].map { |line, kind| { "line" => line, "kind" => kind } } } if prompt.include?("numbered lines of what was said in")

        { "said" => "Oolong.", "ads" => [ { "first" => 1, "last" => 1 }, { "first" => 2, "last" => 3 }, { "first" => 3, "last" => 99 }, "x" ] }
      end
      real = Resource.method(:for_role)
      Resource.define_singleton_method(:for_role) { |_role| model }
      begin
        Episode::Reading.new(episode).call
      ensure
        Resource.define_singleton_method(:for_role, real)
      end

      assert_equal [ { "from" => 60.0, "to" => 180.0 } ], episode.ads
      assert_equal "Oolong, explained.", episode.gist
      assert_predicate episode, :read?
      assert_includes asked.first, "1 This is brought to you"
    end

    held = detail(episodes_of(id).sole["id"])
    assert_equal [ "Oolong, explained.", [] ], held.values_at("gist", "ads")
  end

  test "a long transcript is read in parts that keep its numbering" do
    moments = Array.new(200) { |index| Episode::Moment.new(at: index * 10, till: (index * 10) + 9, words: "word " * 20) }
    parts = Episode::Reading.parts(moments)

    assert_operator parts.size, :>, 2
    assert_equal (0...200).to_a, parts.flatten(1).map(&:last)
    assert(parts.all? { |part| part.sum { |moment, _| moment.words.length } <= Episode::Reading::LETTERS })
  end

  test "a saved episode keeps its show, date, and notes, and an older one gets them later" do
    id = follow!(publish(item("one")))
    perform_enqueued_jobs(only: SaveEpisodeJob) { execute(SAVE, variables: { id: episodes_of(id).sole["id"] }) }

    Tenant.switch(@tenant) do
      episode = Episode.sole
      analysis = episode.feed.analyses.last
      Analyzer::Media.new(episode.feed, analysis: analysis).detailed
      held = analysis.reload.step_result("podcast")
      assert_equal [ "Tea Time", "Episode one", "Ana Leaf" ], held.values_at("show", "episode", "author")
      assert_match(/Notes here/, held["description"])

      Analysis.update_all(steps: {}, status: "done", created_at: 1.day.ago)
      analysis.reload
      assert_equal [ episode ], Episode.owed_a_hearing(listening: false).to_a
      analysis.write_step!("podcast", { "result" => held })
      assert_empty Episode.owed_a_hearing(listening: false)
      assert_equal [ episode ], Episode.owed_a_hearing(listening: true).to_a
      episode.heard!("[00:00:00] Hello.")
      assert_empty Episode.owed_a_hearing(listening: true)
      analysis.write_step!("signal", { "result" => { "silences" => [ [ 10.0, 10.6 ], [ 20.0, 23.0 ] ] } })
      assert_equal [ { "from" => 20.25, "to" => 22.75 } ], Episode.find(episode.id).silences
    end
  end

  private

    def import(opml) = execute("mutation($opml: String!) { importPodcasts(input: { opml: $opml }) { count } }", variables: { opml: opml })

    def up_next(as: bearer) = execute("{ upNext { title podcast { title } } }", as: as).dig("data", "upNext").pluck("title")

    def said(term)
      execute("query($term: String!) { saidInEpisodes(term: $term) { at words episode { title podcast { title } } } }", variables: { term: term })
        .dig("data", "saidInEpisodes")
    end

    def detail(id)
      execute("query($id: ID!) { episode(id: $id) { gist chapters { at title } ads { from to } silences { from to } moments { at till words } } }",
              variables: { id: id }).dig("data", "episode")
    end

    def answering(answer)
      real = Download.method(:of)
      Download.define_singleton_method(:of) do |url, **given|
        bytes = answer.call(url)
        next real.call(url, **given) unless bytes

        Download::Got.new(url: url, final_url: url, filename: "x", content_type: "text/javascript", bytes: bytes)
      end
      yield
    ensure
      Download.singleton_class.remove_method(:of)
      Download.define_singleton_method(:of, real)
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

    def follow!(address)
      execute(FOLLOW, variables: { address: address }).then { |said| said.dig("data", "followPodcast", "podcast", "id") || flunk(said.to_json) }
    end

    def refusal(address) = execute(FOLLOW, variables: { address: address })["errors"].sole["message"]

    def kept(id, seconds, finished: false)
      execute(KEEP, variables: { id: id, seconds: seconds, finished: finished }).dig("data", "keepPlace", "episode")
    end

    def episodes_of(id, saved: false, as: bearer)
      execute(SHOW, variables: { id: id, saved: saved }, as: as).dig("data", "podcast", "episodes")
    end

    def item(name, days: 0, title: nil)
      audio = @web.serve_body("/audio/#{name}.mp3", "sound of #{name}", content_type: "audio/mpeg")

      <<~XML
        <item><title>#{title || "Episode #{name}"}</title><guid>#{name}</guid><pubDate>#{days.days.ago.rfc2822}</pubDate>
        <description><![CDATA[<p>Notes here</p><p>with <a href="javascript:x">a link</a></p><script>bad()</script>]]></description>
        <itunes:duration>1:02:03</itunes:duration><enclosure url="#{audio}" type="audio/mpeg" length="5"/></item>
      XML
    end

    def publish(*items, art: nil)
      @web.serve_body("/tea.xml", <<~XML)
        <?xml version="1.0"?><rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:podcast="https://podcastindex.org/namespace/1.0"><channel>
        <title>Tea Time</title><itunes:author>Ana Leaf</itunes:author><description>All about tea.</description><link>https://tea.example/</link>
        #{%(<itunes:image href="#{art}"/>) if art}#{items.join}</channel></rss>
      XML
    end
end
