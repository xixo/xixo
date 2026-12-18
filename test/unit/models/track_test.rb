require "test_helper"
require_relative "../../support/machines"

class TrackTest < ActiveSupport::TestCase
  include Machines

  AUDIO = [ { "type" => "audio", "codec" => "flac" } ].freeze

  setup do
    @tenant = Tenant.create!(subdomain: "music-#{SecureRandom.hex(4)}", name: "Music")
    @machine = machine_on(@tenant, key: "media", folders: [ "/srv/music" ])

    Tenant.switch(@tenant) do
      @machine.greeted!({ "folders" => [ "/srv/music" ], "writable" => [] }, session: "s1")
      @folder = Resource::Filesystem.find_by!(via_id: @machine.id)
    end
  end

  test "a tagged file is filed under its album, with the track number read from the tag" do
    Tenant.switch(@tenant) do
      feed = probed("rips/a.flac", "title" => "So What", "artist" => "Miles Davis", "album" => "Kind of Blue",
                                   "track" => "1/5", "disc" => "1/1", "date" => "1959-08-17", "duration" => 562.4)
      track = feed.track

      assert_equal [ "So What", "Miles Davis", "Kind of Blue", 1, 1, 1959, 562.4 ],
                   [ track.title, track.artist, track.album, track.number, track.disc, track.year, track.seconds ]
      assert_equal Track.key("kind of blue", "in:RIPS"), track.album_key
    end
  end

  test "an untagged file with a numbered name is filed by its folders" do
    Tenant.switch(@tenant) do
      track = probed("Nina Simone/Pastel Blues/03 - Sinnerman.mp3").track

      assert_equal [ "Sinnerman", "Nina Simone", "Pastel Blues", 3 ], [ track.title, track.artist, track.album, track.number ]
    end
  end

  test "an untagged file with a plain name, a voice memo, and a video are not music" do
    Tenant.switch(@tenant) do
      assert_nil probed("inbox/dictation.m4a").track
      assert_nil probed("Voice Memos/01 - Idea.m4a", "artist" => "Me").track
      assert_nil probed("films/01 - Feature.mkv", "artist" => "Someone",
                                                   "streams" => AUDIO + [ { "type" => "video", "codec" => "h264" } ]).track
    end
  end

  test "an untagged file needs an artist folder and an album folder, and a name that starts with a date is not a track" do
    Tenant.switch(@tenant) do
      assert_nil probed("Downloads/01 scan.wav").track
      assert_nil probed("jon/Lectures/12-25 voicemail.m4a").track
      assert_equal 2, probed("Nena/99 Luftballons/02. 99 Luftballons.mp3").track.number
    end
  end

  test "a compilation with no album artist is one album by various artists, and the same title in another folder is another album" do
    Tenant.switch(@tenant) do
      probed("Pulp Fiction/1.mp3", "title" => "Misirlou", "artist" => "Dick Dale", "album" => "Pulp Fiction", "track" => "1")
      probed("Pulp Fiction/2.mp3", "title" => "Jungle Boogie", "artist" => "Kool & the Gang", "album" => "Pulp Fiction", "track" => "2")
      probed("Other/1.mp3", "title" => "Theme", "artist" => "Someone", "album" => "Pulp Fiction")

      albums = Album.heard_by(alice)

      assert_equal [ [ "Pulp Fiction", "Someone", 1 ], [ "Pulp Fiction", "Various Artists", 2 ] ],
                   albums.map { |album| [ album.title, album.artist, album.track_count ] }
      assert_equal "Various Artists", Album.find(albums.last.key, alice).artist
      assert_equal 1, albums.last.tracks(alice, limit: 1).size
      assert_equal albums.last.cover_id, albums.last.cover.id
    end
  end

  test "the catch-up passes over files it cannot file and reaches the music behind them" do
    Tenant.switch(@tenant) do
      probed("old/blank.flac", "album" => "")
      memo = probed("Voice Memos/tagged.m4a", "artist" => "Me")
      song = probed("old/song.flac", "artist" => "Miles Davis", "album" => "Kind of Blue")
      Track.delete_all

      assert_equal [ memo.analysis.id, song.analysis.id ], Track.waiting.map(&:id)

      assert_equal 1, Track.catch_up!
      assert_equal [ song.id ], Track.pluck(:feed_id)
    end
  end

  test "cover art in the file does not make it a video" do
    Tenant.switch(@tenant) do
      feed = probed("rips/b.mp3", "artist" => "Miles Davis", "album" => "Kind of Blue",
                                  "streams" => AUDIO + [ { "type" => "video", "codec" => "mjpeg" } ])

      assert_equal "Kind of Blue", feed.track.album
    end
  end

  test "an album lists its tracks by disc and number, and tags lost on a new reading unfile the track" do
    Tenant.switch(@tenant) do
      second = probed("kob/2.flac", "title" => "Freddie Freeloader", "artist" => "Miles Davis", "album" => "Kind of Blue", "track" => "2")
      first = probed("kob/1.flac", "title" => "So What", "artist" => "Miles Davis", "album" => "Kind of Blue", "track" => "1")
      probed("other/1.flac", "title" => "Sinnerman", "artist" => "Nina Simone", "album" => "Pastel Blues", "track" => "1")

      albums = Album.heard_by(alice)

      assert_equal [ [ "Kind of Blue", "Miles Davis", 2 ], [ "Pastel Blues", "Nina Simone", 1 ] ],
                   albums.map { |album| [ album.title, album.artist, album.track_count ] }
      assert_equal [ first.id, second.id ], albums.first.tracks(alice).map(&:feed_id)

      second.analysis.write_step!("probe", { "result" => { "streams" => AUDIO } })
      Track.file!(second.reload)

      assert_equal 1, Album.find(albums.first.key, alice).track_count
      assert_empty Album.heard_by(nil)
    end
  end

  test "tracks with an artist and no album are kept together as singles, after the albums" do
    Tenant.switch(@tenant) do
      probed("kob/1.flac", "title" => "So What", "artist" => "Miles Davis", "album" => "Kind of Blue")
      probed("loose/b.mp3", "title" => "Zebra", "artist" => "Abba")
      probed("loose/a.mp3", "title" => "Apple", "artist" => "Abba")

      albums = Album.heard_by(alice)

      assert_equal [ "Kind of Blue", "Singles" ], albums.map(&:title)
      assert_equal %w[Apple Zebra], Album.find(Album::SINGLES, alice).tracks(alice).map(&:title)
      assert_nil Album.find(Album::SINGLES, nil)
    end
  end

  test "tracks analyzed before albums existed are filed by the catch-up, and videos are passed over" do
    Tenant.switch(@tenant) do
      song = probed("old/song.flac", "artist" => "Miles Davis", "album" => "Kind of Blue")
      probed("old/film.mkv", "artist" => "Someone", "streams" => AUDIO + [ { "type" => "video", "codec" => "h264" } ])
      Track.delete_all

      assert_equal 1, Track.catch_up!
      assert_equal [ song.id ], Track.pluck(:feed_id)
      assert_equal 0, Track.catch_up!
    end
  end

  test "tracks filed under an old album key are filed again, and details of albums that are gone are removed" do
    Tenant.switch(@tenant) do
      probed("rips/a.flac", "artist" => "Miles Davis", "album" => "Kind of Blue")
      Track.update_all(album_key: "old")
      AlbumDetail.create!(album_key: "old", source: "musicbrainz", looked_at: Time.current)
    end

    RefileTracksJob.perform_now

    Tenant.switch(@tenant) do
      assert_equal [ Track.key("kind of blue", "in:rips") ], Track.pluck(:album_key)
      assert_empty AlbumDetail.all
    end
  end

  private
    def alice
      Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "alice", "scope" => Grant::SCOPES.join(" ")))
    end

    def probed(path, tags = {})
      feed = Reference.discover!(resource: @folder, locator: { "path" => path }, locator_key: path,
                                 mime: "audio/flac", title: File.basename(path)).feed
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("probe", { "result" => { "streams" => AUDIO }.merge(tags) })
      analysis.finished!
      feed.reload
    end
end
