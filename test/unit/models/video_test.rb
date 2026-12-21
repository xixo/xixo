require "test_helper"

class VideoTest < ActiveSupport::TestCase
  HOUR = 3600.0

  test "an episode is read from its name, its season folder, and its show folder" do
    held = Video.named("TV/The Office (US)/Season 2/The.Office.US.S02E03.Office.Olympics.720p.WEB-DL.mkv", seconds: 1300)
    assert_equal [ "episode", "The Office", nil, "US", 2, 3, "Office Olympics" ],
                 held.values_at(:kind, :name, :year, :country, :season, :episode, :episode_title)

    held = Video.named("TV/Doctor Who (2005)/Season 1/S01E01 - Rose.mkv")
    assert_equal [ "Doctor Who", 2005, 1, 1, "Rose" ], held.values_at(:name, :year, :season, :episode, :episode_title)

    held = Video.named("Shows/24/Season 1/24.S01E01.mkv")
    assert_equal [ "24", 1, 1 ], held.values_at(:name, :season, :episode)

    held = Video.named("Shows/Mr.Robot/1x02 - eps1.1.mkv")
    assert_equal [ "Mr Robot", 1, 2 ], held.values_at(:name, :season, :episode)
  end

  test "a movie needs a year in its name or its folder and a feature's length" do
    held = Video.named("Movies/Inception (2010)/Inception.2010.1080p.BluRay.x264.mkv", seconds: 2.5 * HOUR)
    assert_equal [ "movie", "Inception", 2010 ], held.values_at(:kind, :name, :year)

    assert_equal [ "2001 A Space Odyssey", 1968 ], Video.named("Movies/2001 A Space Odyssey (1968).mkv", seconds: 2 * HOUR).values_at(:name, :year)
    assert_equal [ "Blade Runner 2049", 2017 ], Video.named("Movies/Blade Runner 2049 (2017)/movie.mkv", seconds: 2 * HOUR).values_at(:name, :year)

    assert_nil Video.named("Movies/Inception (2010).mkv", seconds: 600)
    assert_nil Video.named("Movies/Inception (2010).mkv")
    assert_nil Video.named("Movies/Inception.mkv", seconds: 2 * HOUR)
  end

  test "home videos, phone videos, and screen recordings are never movies or episodes" do
    [ "Phone/IMG_1234.MOV", "Phone/VID_20200101_101010.mp4", "Phone/PXL_20240101_101010.mp4", "Home/2019-05-01 Beach (2019).mp4",
      "Desktop/Screen Recording 2024-01-01 at 10.00.00.mov", "Home/Birthday 2019.mp4", "Drone/DJI_0001.MP4" ].each do |path|
      assert_nil Video.named(path, seconds: 2 * HOUR), path
    end
  end

  test "episodes of one show share a key, and a show's year or country makes a different one" do
    keys = [ "TV/The Office (US)/Season 1/S01E01.mkv", "TV/The Office (US)/Season 2/S02E05.mkv",
             "Downloads/The.Office.US.S03E01.mkv" ].map { |path| Video.named(path)[:detail_key] }
    assert_equal 1, keys.uniq.size
    assert_not_equal keys.first, Video.named("TV/The Office (UK)/S01E01.mkv")[:detail_key]
  end

  test "a probed video file is filed, and a file that stops matching is taken out" do
    tenant = Tenant.create!(subdomain: "videos-#{SecureRandom.hex(4)}", name: "Videos")

    Tenant.switch(tenant) do
      feed = Feed.create!(type: Feed::FILE, key: "TV/Doctor Who (2005)/Season 1/S01E01 - Rose.mkv",
                          title: "TV/Doctor Who (2005)/Season 1/S01E01 - Rose.mkv")
      analysis = probed(feed, "h264", 2700)

      assert_equal [ "episode", "Doctor Who", 1 ], feed.reload.video.values_at(:kind, :name, :episode)

      still = Feed.create!(type: Feed::FILE, key: "Movies/Inception (2010).mp3", title: "Movies/Inception (2010).mp3")
      probed(still, "mjpeg", 9000)
      assert_nil still.reload.video

      feed.update!(title: "Phone/IMG_0001.MOV")
      Video.file!(feed, analysis)
      assert_nil feed.reload.video
    end
  end

  private
    def probed(feed, codec, seconds)
      analysis = Analysis.open!(feed: feed, cause: "manual")
      analysis.write_step!("probe", { "result" => { "streams" => [ { "type" => "video", "codec" => codec }, { "type" => "audio" } ],
                                                    "duration" => seconds } })
      analysis.finished!
      analysis
    end
end
