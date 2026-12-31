require "test_helper"

class MusicbrainzResourceTest < ActiveSupport::TestCase
  MBID = "a1b2c3d4-0000-4000-8000-000000000001".freeze
  OTHER = "a1b2c3d4-0000-4000-8000-000000000002".freeze

  FOUND = { releases: [
    { id: OTHER, score: 100, title: "Kind of Blue (Legacy Edition)", "track-count" => 21, date: "2009",
      "artist-credit" => [ { name: "Miles Davis" } ] },
    { id: OTHER, score: 100, title: "Kind of Blue", "track-count" => 5, date: "1997",
      "artist-credit" => [ { name: "Someone Else" } ] },
    { id: MBID, score: 100, title: "Kind of Blue", "track-count" => 2, date: "1959-08-17", status: "Official",
      "artist-credit" => [ { name: "Miles Davis" } ] },
    { id: OTHER, score: 60, title: "Kind of Blue", "track-count" => 2, date: "1950", "artist-credit" => [ { name: "Miles Davis" } ] }
  ] }.freeze

  RELEASE = {
    id: MBID, title: "Kind of Blue", date: "1987-03-01", "artist-credit" => [ { name: "Miles Davis" } ],
    "release-group" => { "first-release-date" => "1959-08-17" },
    media: [ { position: 1, tracks: [
      { position: 1, title: "So What", length: 562_000 },
      { position: 2, title: "Freddie Freeloader", length: 586_000 }
    ] } ]
  }.freeze

  setup do
    Resource::Musicbrainz.spacing = 0
    @tenant = Tenant.create!(subdomain: "mb-#{SecureRandom.hex(4)}", name: "Music")

    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?}).to_return(json(FOUND))
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release/#{MBID}\?}).to_return(json(RELEASE))
    stub_request(:get, "https://coverartarchive.org/release/#{MBID}/front-500")
      .to_return(status: 200, headers: { "Content-Type" => "image/jpeg" }, body: "JPEG")
  end

  teardown { Resource::Musicbrainz.spacing = nil }

  test "the release with the same title, artist, and track count is chosen, with its tracks and cover" do
    found = Tenant.switch(@tenant) { music.release(album: "kind of blue", artist: "MILES DAVIS", tracks: 2) }

    assert_equal [ MBID, "Kind of Blue", "Miles Davis", 1959 ], found.values_at(:id, :title, :artist, :year)
    assert_equal [ { "disc" => 1, "number" => 1, "title" => "So What", "seconds" => 562.0 },
                   { "disc" => 1, "number" => 2, "title" => "Freddie Freeloader", "seconds" => 586.0 } ], found[:tracks]
    assert_equal({ type: "image/jpeg", body: "JPEG" }, found[:cover])
    assert_requested(:get, %r{musicbrainz\.org/ws/2/release\?}) do |request|
      request.headers["User-Agent"].include?("xixo") && request.uri.query_values["query"] == %(release:"kind of blue" AND artist:"MILES DAVIS")
    end
  end

  test "an artist matches when the release credits them apart, or under a longer name" do
    pick = ->(artist, credits) do
      listed = [ { "id" => MBID, "score" => 100, "title" => "Nova", "track-count" => 8,
                   "artist-credit" => credits.map { |name| { "name" => name } } } ]
      Resource::Musicbrainz.pick(listed, album: "Nova", artist: artist, tracks: 8)
    end
    longer = [ { "id" => MBID, "score" => 100, "title" => "Nova", "track-count" => 12,
                 "artist-credit" => [ { "name" => "Daft Punk Tribute Band" } ] } ]

    assert_nil Resource::Musicbrainz.pick(longer, album: "Nova", artist: "Daft Punk", tracks: 8)
    assert_nil Resource::Musicbrainz.pick(longer, album: "Nova", artist: "Daft Punk")

    assert pick.call("Burial + Four Tet", %w[Burial] + [ "Four Tet" ])
    assert pick.call("Iron & Wine and Calexico", [ "Calexico", "Iron & Wine" ])
    assert pick.call("A Silver Mt. Zion", [ "The Silver Mt. Zion Memorial Orchestra & Tra-La-La Band" ])
    assert_nil pick.call("Low", [ "Low Roar" ])
    assert_nil pick.call("Four Tet", [ "Someone Else" ])
  end

  test "an album the artist search misses is looked for by its title alone" do
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?})
      .with(query: hash_including("query" => %(release:"Nova" AND artist:"Burial + Four Tet")))
      .to_return(json(releases: []))
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?})
      .with(query: hash_including("query" => %(release:"Nova")))
      .to_return(json(releases: [ { id: MBID, score: 100, title: "Nova", "track-count" => 2,
                                    "artist-credit" => [ { name: "Burial" }, { name: "Four Tet" } ] } ]))

    found = Tenant.switch(@tenant) { music.release(album: "Nova", artist: "Burial + Four Tet", tracks: 2) }

    assert_equal MBID, found[:id]
  end

  test "nothing is taken when no release is a sure match" do
    found = Tenant.switch(@tenant) { music.release(album: "Kind of Blue", artist: "Nobody", tracks: 2) }

    assert_nil found
    assert_not_requested :get, %r{coverartarchive}
  end

  test "a cover that is not a picture is left out, and covers can be turned off" do
    stub_request(:get, "https://coverartarchive.org/release/#{MBID}/front-500")
      .to_return(status: 200, headers: { "Content-Type" => "text/html" }, body: "<html>")

    Tenant.switch(@tenant) do
      assert_nil music.release(album: "Kind of Blue", artist: "Miles Davis")[:cover]

      WebMock.reset_executed_requests!
      assert_nil music("covers" => "false").release(album: "Kind of Blue", artist: "Miles Davis")[:cover]
      assert_not_requested :get, %r{coverartarchive}
    end
  end

  test "an album whose release has no cover takes the cover of its release group" do
    group = "a1b2c3d4-0000-4000-8000-000000000009"
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release/#{MBID}\?})
      .to_return(json(RELEASE.merge("release-group" => { "id" => group, "first-release-date" => "1959-08-17" })))
    stub_request(:get, "https://coverartarchive.org/release/#{MBID}/front-500").to_return(status: 404)
    stub_request(:get, "https://coverartarchive.org/release-group/#{group}/front-500")
      .to_return(status: 200, headers: { "Content-Type" => "image/png" }, body: "PNG")

    Tenant.switch(@tenant) do
      assert_equal({ type: "image/png", body: "PNG" }, music.release(album: "Kind of Blue", artist: "Miles Davis")[:cover])
    end
  end

  test "a cover that fails to download is asked for again, and does not hold up the album after it" do
    other = "a1b2c3d4-0000-4000-8000-000000000007"
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release/#{MBID}\?}).to_return(json(RELEASE))
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release/#{other}\?}).to_return(json(RELEASE.merge("id" => other)))
    stub_request(:get, "https://coverartarchive.org/release/#{MBID}/front-500").to_return(status: 500)
    stub_request(:get, "https://coverartarchive.org/release/#{other}/front-500")
      .to_return(status: 200, headers: { "Content-Type" => "image/png" }, body: "PNG")

    Tenant.switch(@tenant) do
      failing = AlbumDetail.create!(album_key: "f" * 24, source: "musicbrainz", source_id: MBID, looked_at: Time.current)
      fine = AlbumDetail.create!(album_key: "g" * 24, source: "musicbrainz", source_id: other, looked_at: Time.current)

      assert_equal 1, AlbumDetail.cover_up!(music)
      assert_nil failing.reload.cover_looked_at
      assert_equal "PNG", fine.reload.cover
    end
  end

  test "a matched album with no cover is asked for one again, once, and then left for a month" do
    group = "a1b2c3d4-0000-4000-8000-000000000009"
    asked = stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release/#{MBID}\?})
            .to_return(json(RELEASE.merge("release-group" => { "id" => group })))
    stub_request(:get, "https://coverartarchive.org/release/#{MBID}/front-500").to_return(status: 404)
    from_group = stub_request(:get, "https://coverartarchive.org/release-group/#{group}/front-500").to_return(status: 404)

    Tenant.switch(@tenant) do
      held = music
      detail = AlbumDetail.create!(album_key: "k" * 24, source: "musicbrainz", source_id: MBID, looked_at: Time.current)

      assert_equal 0, AlbumDetail.cover_up!(held)
      assert_equal 0, AlbumDetail.cover_up!(held)
      assert_requested asked, times: 1
      assert_not_nil detail.reload.cover_looked_at

      detail.update!(cover_looked_at: 31.days.ago)
      remove_request_stub(from_group)
      stub_request(:get, "https://coverartarchive.org/release-group/#{group}/front-500")
        .to_return(status: 200, headers: { "Content-Type" => "image/jpeg" }, body: "JPEG")

      assert_equal 1, AlbumDetail.cover_up!(held)
      assert_equal "JPEG", detail.reload.cover
      assert_equal "image/jpeg", detail.cover_type
    end
  end

  test "a busy answer is asked again, and a server that stays busy fails" do
    stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?})
      .to_return({ status: 503, body: "busy" }, json(FOUND))

    Tenant.switch(@tenant) do
      assert_equal MBID, music.release(album: "Kind of Blue", artist: "Miles Davis", tracks: 2)[:id]

      stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?}).to_return(status: 503, body: "busy")
      assert_raises(Resource::Failed) { music.release(album: "Kind of Blue", artist: "Miles Davis") }
    end
  end

  test "quotes in a title cannot change the search" do
    Tenant.switch(@tenant) { music.release(album: %(Say "Hi" OR artist:x), artist: "Miles Davis") }

    assert_requested(:get, %r{musicbrainz\.org/ws/2/release\?}) do |request|
      request.uri.query_values["query"] == %(release:"Say \\"Hi\\" OR artist:x" AND artist:"Miles Davis")
    end
  end

  test "found details fill the missing year and track numbers, keep what the files say, and serve the cover to a reader" do
    Tenant.switch(@tenant) do
      first = song("a.flac", "title" => "So What")
      second = song("b.flac", "title" => "Freddie Freeloader", "track" => "9", "date" => "1960")

      assert_equal 1, AlbumDetail.look_up!(music)
      assert_equal [ 1, 1959 ], first.track.reload.values_at(:number, :year)
      assert_equal [ 9, 1960 ], second.track.reload.values_at(:number, :year)

      album = Album.heard_by(nil).first

      assert_match %r{\A/albums/#{album.key}/cover\?v=\d+\z}, album.art_url
      assert_equal "JPEG", Album.cover(album.key, nil).cover
      assert_empty AlbumDetail.wanted

      Track.file!(first.reload)
      assert_equal 1, first.track.reload.number
    end
  end

  test "an album that matched nothing is not asked about again for a month" do
    Tenant.switch(@tenant) do
      song("a.flac", "title" => "So What", "artist" => "Nobody")

      assert_equal 0, AlbumDetail.look_up!(music)
      assert_empty AlbumDetail.wanted
      assert_nil Album.heard_by(nil).first.art_url

      AlbumDetail.update_all(looked_at: 31.days.ago)
      assert_equal 1, AlbumDetail.wanted.size
    end
  end

  test "a track filed after its album was matched gets the found number and year" do
    Tenant.switch(@tenant) do
      song("a.flac", "title" => "So What")
      assert_equal 1, AlbumDetail.look_up!(music)

      late = song("b.flac", "title" => "Freddie Freeloader")

      assert_equal [ 2, 1959 ], late.track.values_at(:number, :year)
    end
  end

  test "an album whose lookup fails is put off for a day, and the albums after it are still asked about" do
    Tenant.switch(@tenant) do
      song("a.flac", "title" => "Broken", "album" => "Broken", "artist" => "Miles Davis")
      song("b.flac", "title" => "So What")
      stub_request(:get, %r{\Ahttps://musicbrainz\.org/ws/2/release\?.*Broken}).to_return(status: 500)

      assert_equal 1, AlbumDetail.look_up!(music)
      assert_empty AlbumDetail.wanted

      AlbumDetail.where(source_id: nil).update_all(looked_at: 2.days.ago - AlbumDetail::RETRY_AFTER + AlbumDetail::RETRY_FAILED_AFTER)
      assert_equal [ "Broken" ], AlbumDetail.wanted.map(&:second)
    end
  end

  test "one attached for a person looks up only the albums that person can see" do
    Tenant.switch(@tenant) do
      theirs = song("a.flac", "title" => "So What", "album" => "Private", "artist" => "Miles Davis")
      theirs.update_columns(readers: [ "someone-else" ])
      song("b.flac", "title" => "So What")
      music.update_columns(owner_subject: "usr-1")

      LookUpAlbumsJob.perform_now

      assert_equal [ "Private" ], AlbumDetail.wanted.map(&:second)
      assert_not_requested(:get, %r{musicbrainz\.org/ws/2/release\?.*Private})
      assert_equal 1, AlbumDetail.found.count
    end
  end

  test "a various artists album is matched only when the track count is the same" do
    listed = [ { "id" => MBID, "score" => 100, "title" => "Greatest Hits", "track-count" => 17,
                 "artist-credit" => [ { "name" => "Queen" } ] } ]

    assert_nil Resource::Musicbrainz.pick(listed, album: "Greatest Hits", artist: "Various Artists", tracks: 12)
    assert_nil Resource::Musicbrainz.pick(listed, album: "Greatest Hits", artist: "Various Artists")
    assert_equal MBID, Resource::Musicbrainz.pick(listed, album: "Greatest Hits", artist: "Various Artists", tracks: 17)["id"]
  end

  private
    def music(**details)
      Resource::Musicbrainz.create!(key: "music-#{SecureRandom.hex(3)}", name: "Music", details: details)
    end

    def json(body)
      { status: 200, headers: { "Content-Type" => "application/json" }, body: body.to_json }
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
