require "test_helper"

class SegmentsTest < ActionDispatch::IntegrationTest
  include McpClient
  include FakeDisk::Helpers

  setup do
    @tenant = Tenant.create!(subdomain: "cuts-#{SecureRandom.hex(4)}", name: "Cuts")
    @root = Pathname.new(Dir.mktmpdir("cuts"))
    @root.join("movie.mkv").binwrite("not really a movie")
    @root.join("clip.mp4").binwrite("not really a clip")
    FakeDisk.cuts.clear
    FakeDisk.tracks.clear
    FakeDisk.videos["movie.mkv"] = { "duration" => 20.5, "video" => "h264", "audio" => "dts",
                                     "keyframes" => [ 0.0, 4.0, 8.0, 12.0, 16.0, 20.0 ] }

    Tenant.switch(@tenant) do
      @folder = disk_folder(@root, key: "movies-#{SecureRandom.hex(3)}", name: "Movies")
      @movie = create_feed(mime: "video/x-matroska", resource: @folder, locator_key: "movie.mkv", locator: { "path" => "movie.mkv" }).references.first
      @clip = create_feed(mime: "video/mp4", resource: @folder, locator_key: "clip.mp4", locator: { "path" => "clip.mp4" }).references.first
    end

    connect!(@tenant)
  end

  teardown do
    FakeDisk.videos.delete("movie.mkv")
    FileUtils.rm_rf(@root)
  end

  test "a Matroska movie plays as a playlist of parts that each start on a keyframe" do
    get "/references/#{@movie.id}/stream", headers: reader

    assert_response :success
    assert_equal "application/vnd.apple.mpegurl", response.media_type
    assert_equal "private, no-store", response.headers["Cache-Control"]

    lines = response.body.lines(chomp: true)
    assert_equal "#EXTM3U", lines.first
    assert_equal "#EXT-X-ENDLIST", lines.last
    assert_equal %w[stream?part=0 stream?part=1 stream?part=2], lines.grep(/\Astream/)
    assert_equal [ "#EXTINF:8.000,", "#EXTINF:8.000,", "#EXTINF:4.500," ], lines.grep(/\A#EXTINF/)
    assert_includes lines, "#EXT-X-TARGETDURATION:8"
  end

  test "a part is cut on the machine just before its keyframes, and sound a phone cannot play is converted" do
    get "/references/#{@movie.id}/stream?part=1", headers: reader

    assert_response :success
    assert_equal "video/mp2t", response.media_type
    assert_equal [ [ "movie.mkv", 7.9995, 15.9995, "aac" ] ], FakeDisk.cuts
    assert_equal "cut movie.mkv 7.9995-15.9995 aac", response.body
  end

  test "the sound track the video marks as its default is the one cut" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("track" => 2)

    get "/references/#{@movie.id}/stream?part=0", headers: reader

    assert_response :success
    assert_equal 2, FakeDisk.tracks.last
  end

  test "a browser that cannot play surround sound asks for plain sound in every part" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("audio" => "ac3")

    get "/references/#{@movie.id}/stream?plain=1", headers: reader
    assert_equal %w[stream?part=0&plain=1 stream?part=1&plain=1 stream?part=2&plain=1], response.body.lines.map(&:chomp).grep(/\Astream/)

    get "/references/#{@movie.id}/stream?part=0&plain=1", headers: reader
    assert_response :success
    assert_equal "aac", FakeDisk.cuts.last.last
  end

  test "sound a phone can play is copied" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("audio" => "ac3")

    get "/references/#{@movie.id}/stream?part=0", headers: reader

    assert_response :success
    assert_equal "copy", FakeDisk.cuts.last.last
  end

  test "a part past the end, or named by something other than a number, is not found" do
    get "/references/#{@movie.id}/stream?part=3", headers: reader
    assert_response :unprocessable_entity

    get "/references/#{@movie.id}/stream?part=one", headers: reader
    assert_response :not_found
  end

  test "a picture other than H.264 is refused in words" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("video" => "hevc")

    get "/references/#{@movie.id}/stream", headers: reader

    assert_response :unprocessable_entity
    assert_equal "xixo plays this video's picture only when it is H.264, and it is hevc.", response.body
  end

  test "a file the phone already plays, or a machine that cannot cut, has no playlist" do
    get "/references/#{@clip.id}/stream", headers: reader
    assert_response :not_found

    Tenant.switch(@tenant) do
      machine = @folder.machine
      machine.update!(details: machine.details.merge("machine" => machine.machine.merge("cuts" => false)))
    end

    get "/references/#{@movie.id}/stream", headers: reader
    assert_response :not_found
  end

  test "a machine that does not lend its files has no playlist" do
    Tenant.switch(@tenant) do
      machine = @folder.machine
      machine.update!(details: machine.details.merge("machine" => machine.machine.merge("lend" => false)))
    end

    get "/references/#{@movie.id}/stream", headers: reader
    assert_response :not_found
  end

  test "a video that does not start at zero is cut from where it starts" do
    FakeDisk.videos["movie.mkv"] = { "start" => 600.0, "duration" => 20.5, "video" => "h264", "audio" => "ac3",
                                     "keyframes" => [ 600.0, 608.0, 616.0 ] }

    get "/references/#{@movie.id}/stream", headers: reader
    assert_equal [ "#EXTINF:8.000,", "#EXTINF:8.000,", "#EXTINF:4.500," ], response.body.lines(chomp: true).grep(/\A#EXTINF/)

    get "/references/#{@movie.id}/stream?part=2", headers: reader
    assert_equal [ "movie.mkv", 615.9995, 620.5, "copy" ], FakeDisk.cuts.last
  end

  test "a sliver after the last keyframe joins the part before it" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("duration" => 16.4)

    get "/references/#{@movie.id}/stream", headers: reader

    assert_equal [ "#EXTINF:8.000,", "#EXTINF:8.400," ], response.body.lines(chomp: true).grep(/\A#EXTINF/)
  end

  test "a 10-bit picture is refused in words, and the machine is asked about it once" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("pixels" => "yuv420p10le")

    kept = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    get "/references/#{@movie.id}/stream", headers: reader
    assert_response :unprocessable_entity
    assert_match(/8-bit H.264 only, and this picture is yuv420p10le/, response.body)

    FakeDisk.videos.delete("movie.mkv")
    get "/references/#{@movie.id}/stream", headers: reader
    assert_response :unprocessable_entity
  ensure
    Rails.cache = kept
  end

  test "a playlist needs a reader of the catalog" do
    get "/references/#{@movie.id}/stream", headers: host_for(@tenant)

    assert_response :unauthorized
  end

  test "one pass opens the playlist and every part of it" do
    assert_match Pass::OPENS["GET"].last, "/references/#{@movie.id}/stream"
    assert_no_match Pass::OPENS["GET"].last, "/references/#{@movie.id}/streams"
  end

  test "a TV plays a Matroska movie from its link, in parts with plain sound, without signing in" do
    FakeDisk.videos["movie.mkv"] = FakeDisk.videos["movie.mkv"].merge("audio" => "ac3")
    link = cast_link(@movie)

    assert_match(%r{\A/cast/video\.m3u8\?token=}, link.fetch("url"))
    assert_equal "application/vnd.apple.mpegurl", link.fetch("contentType")

    get link.fetch("url"), headers: host_for(@tenant)

    assert_response :success
    assert_equal "*", response.headers["Access-Control-Allow-Origin"]
    parts = response.body.lines.map(&:chomp).grep(/\Avideo\.ts/)
    assert_equal 3, parts.size
    assert_match(/\Avideo\.ts\?token=[^&]+&part=0\z/, parts.first)

    get "/cast/#{parts.first}", headers: host_for(@tenant)

    assert_response :success
    assert_equal "video/mp2t", response.media_type
    assert_equal "aac", FakeDisk.cuts.last.last

    get "/cast/#{parts.first.sub("part=0", "part=9")}", headers: host_for(@tenant)
    assert_response :unprocessable_entity
  end

  test "a TV plays an MP4 from its link as the file it is" do
    Tenant.switch(@tenant) { @clip.update!(size: 17) }
    link = cast_link(@clip)

    assert_match(%r{\A/cast/video\.mp4\?token=}, link.fetch("url"))
    assert_equal "video/mp4", link.fetch("contentType")

    get link.fetch("url"), headers: host_for(@tenant).merge("Range" => "bytes=4-9")

    assert_response :partial_content
    assert_equal "really", response.body
  end

  private

    def cast_link(reference)
      post "/graphql", headers: reader, as: :json, params: {
        query: "query($paths: [String!]!) { castLinks(paths: $paths) { path url contentType } }",
        variables: { paths: [ "/references/#{reference.id}/content" ] }
      }
      response.parsed_body.dig("data", "castLinks").sole
    end

    def reader
      host_for(@tenant).merge(bearer(@tenant, [ "xixo:catalog:read" ]))
    end
end
