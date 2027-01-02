require "test_helper"
require_relative "../../support/fake_model_server"

class MediaAnalyzerTest < ActiveSupport::TestCase
  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "med-#{SecureRandom.hex(4)}", name: "Media")
    @bucket = "med-#{SecureRandom.hex(6)}"

    Tenant.switch(@tenant) do
      @resource = Resource::S3.create!(
        key: @bucket,
        details: {
          "endpoint" => ENV.fetch("S3_ENDPOINT", "http://127.0.0.1:9000"),
          "region" => ENV.fetch("S3_REGION", "us-east-1")
        },
        credentials: {
          "access_key_id" => ENV.fetch("S3_ACCESS_KEY_ID", "xixo"),
          "secret_access_key" => ENV.fetch("S3_SECRET_ACCESS_KEY", "xixoxixo")
        }
      )
    end

    @resource.client.create_bucket(bucket: @bucket)
    upload "tone.m4a"
    upload "clip.mp4"
    upload "standup.m4a"

    Tenant.switch(@tenant) { SyncResourceJob.perform_now(@tenant.id, @resource.id) }
  end

  teardown do
    ENV.delete("XIXO_INFERENCE_ORIGINS")

    @resource.client.list_objects_v2(bucket: @bucket).contents.each do |object|
      @resource.client.delete_object(bucket: @bucket, key: object.key)
    end
    @resource.client.delete_bucket(bucket: @bucket)
  rescue Aws::S3::Errors::NoSuchBucket
    nil
  end

  test "a recording is its own kind rather than an anonymous file" do
    assert_equal "audio/mpeg", MimeType.for_filename("standup.mp3")
    assert_equal "video/quicktime", MimeType.for_filename("demo.mov")

    Tenant.switch(@tenant) do
      assert_equal "audio/mp4", feed_at("tone.m4a").mime
      assert_equal "video/mp4", feed_at("clip.mp4").mime
    end
  end

  test "both kinds reach the media analyzer" do
    Tenant.switch(@tenant) do
      assert_instance_of Analyzer::Media, Analyzer.for(feed_at("tone.m4a"))
      assert_instance_of Analyzer::Media, Analyzer.for(feed_at("clip.mp4"))
    end
  end

  test "an audio file yields its length and its streams" do
    analyze_feed_at "tone.m4a"

    Tenant.switch(@tenant) do
      probe = steps_at("tone.m4a").dig("probe", "result")

      assert_in_delta 1.0, probe["duration"], 0.2
      assert_equal [ "audio" ], probe["streams"].map { |stream| stream["type"] }
      assert_equal 16_000, probe["streams"].first["sample_rate"]
    end
  end

  test "a video yields its picture as well as its sound" do
    analyze_feed_at "clip.mp4"

    Tenant.switch(@tenant) do
      streams = steps_at("clip.mp4").dig("probe", "result", "streams")
      video = streams.find { |stream| stream["type"] == "video" }

      assert_equal 160, video["width"]
      assert_equal 120, video["height"]
      assert_includes streams.map { |stream| stream["type"] }, "audio"
    end
  end

  test "with no backend serving transcription the recording is still catalogued, and the log says why it is silent" do
    analyze_feed_at "tone.m4a"

    Tenant.switch(@tenant) do
      steps = steps_at("tone.m4a")

      assert steps.dig("probe", "result").present?, "metadata does not need a model"
      assert_not steps.key?("transcript"), "an unconfigured transcriber is skipped, not a failed step"
      assert_match(/transcript : no model backend serves transcription/, Analysis.newest_first.first.logs)
    end
  end

  test "a backend that refuses the recording leaves a failed step that names it" do
    listening!.refuse_transcription(500)

    analyze_feed_at "tone.m4a"

    Tenant.switch(@tenant) do
      assert_match(/\Awhisper: 127\.0\.0\.1 answered 500/, steps_at("tone.m4a").dig("transcript", "error", "message"))
    end
  end

  test "the length reaches the prompt, so a summary can say how long it runs" do
    analyze_feed_at "clip.mp4"

    Tenant.switch(@tenant) do
      analyzer = Analyzer::Media.new(feed_at("clip.mp4"), analysis: analysis_at("clip.mp4"))

      assert_match(/Length: 1 second/, analyzer.summary_prompt)
      assert_match(/video h264 160×120/, analyzer.summary_prompt)
    end
  end

  test "what was said becomes text, and the text becomes searchable" do
    server = listening!.transcribes([ 0.4, " Morning, quick standup." ], [ 3.2, "Send the invoice for 4,200 today." ], [ 65.0, "  " ])

    analyze_feed_at "standup.m4a"
    SearchIndex.refresh!

    Tenant.switch(@tenant) do
      transcript = steps_at("standup.m4a").dig("transcript", "result")

      assert_equal "[00:00:00] Morning, quick standup.\n[00:00:03] Send the invoice for 4,200 today.", transcript,
                   "each line opens with the moment it was said, and a segment with nothing said is dropped"
      assert_equal [ { "model" => "whisper-1", "format" => "verbose_json", "wav" => true } ], server.heard

      assert_equal [ "standup.m4a" ], Feed.search("invoice", mime: "audio/mp4").pluck(:title),
                   "a spoken word is a searchable word or the transcript was for nothing"
    end
  end

  test "a long recording heard in parts is transcribed part by part, each line at its moment in the whole" do
    server = listening!.transcribes([ 2.0, "The ship leaves at dawn." ]).transcribes([ 61.5, "Nobody saw the letter." ], [ 70.0, " " ])
    FakeLink.script = lambda do |*|
      FakeLink.extracted(
        { "probe" => { "duration" => 9000.0, "streams" => [ { "type" => "audio", "codec" => "aac", "channels" => 2 } ] } },
        files: [ { role: "audio", name: "heard-1.wav", mime: "audio/wav", at: 1950.0 },
                 { role: "audio", name: "heard-0.wav", mime: "audio/wav", at: 450.0 } ],
        dropped: { "transcript" => "2 parts of 00:10:00 each, spread across 02:30:00, were heard" }, extractor: "media"
      )
    end

    analyze_feed_at "standup.m4a"

    Tenant.switch(@tenant) do
      steps = steps_at("standup.m4a")

      assert_equal "[00:07:32] The ship leaves at dawn.\n[00:33:31] Nobody saw the letter.", steps.dig("transcript", "result")
      assert_equal 2, server.heard.size, "each part is its own request, so no request carries the whole film"
    end
  end

  test "a long video's frames are captioned eight at most, spread across it" do
    media = Analyzer::Media.allocate

    assert_equal [ 1, 4, 7, 10, 13, 16, 19, 22 ], media.send(:spread, (0...24).to_a)
    assert_equal [ 0, 1, 3, 4, 5, 6, 8, 9 ], media.send(:spread, (0...10).to_a)
    assert_equal (0...7).to_a, media.send(:spread, (0...7).to_a)
  end

  test "a video's frames are captioned with the moment they come from" do
    require_relative "../../support/fake_model_server"
    server = FakeModelServer.current
    server.reset!.serves("gemma3:4b")
    ENV["XIXO_INFERENCE_ORIGINS"] = server.origin
    Tenant.switch(@tenant) do
      Resource::OpenaiCompatible.create!(key: "ollama",
                                         details: { "base_url" => server.base_url, "models" => { "vision" => "gemma3:4b" } })
    end
    server.answer_json(caption: "A red bicycle leans against a blue door.")

    analyze_feed_at "clip.mp4"

    Tenant.switch(@tenant) do
      feed = feed_at("clip.mp4")

      assert_equal [ { "at" => "00:00:00", "caption" => "A red bicycle leans against a blue door." } ],
                   steps_at("clip.mp4").dig("scenes", "result")
      assert_equal "[00:00:00] A red bicycle leans against a blue door.", feed.described_text
      assert_match(/a frame from a video, 00:00:00 into it/, server.prompts.first)
      assert_equal 1, server.attachments.last.length
    end
  ensure
    ENV.delete("XIXO_INFERENCE_ORIGINS")
  end

  test "a recording with no sound in it is not silently reported as heard" do
    listening!

    @resource.client.put_object(
      bucket: @bucket, key: "silent.mp4",
      body: File.binread(Rails.root.join("test/fixtures/files/silent.mp4"))
    )

    Tenant.switch(@tenant) { SyncResourceJob.perform_now(@tenant.id, @resource.id) }
    analyze_feed_at "silent.mp4"

    Tenant.switch(@tenant) do
      steps = steps_at("silent.mp4")

      assert steps.dig("probe", "result").present?
      assert_match(/carries no audio/, steps.dig("transcript", "error", "message"))
    end
  end

  test "a recording is measured for loudness, peak, dynamics and spectrum, and the prompt hears it" do
    analyze_feed_at "standup.m4a"

    Tenant.switch(@tenant) do
      signal = steps_at("standup.m4a").dig("signal", "result")

      assert_operator signal["loudness"], :<, 0
      assert_operator signal["peak"], :<=, 0
      assert signal["range"].present?
      assert_operator signal["centroid"], :>, 0
      assert signal["flatness"].present?
      assert_not signal["silent_throughout"]

      prompt = Analyzer::Media.new(feed_at("standup.m4a"), analysis: analysis_at("standup.m4a")).summary_prompt
      assert_match(/Sound: \w+ dynamics, \w+ brightness, \w+ texture\./, prompt)
      assert_match(/Loudness: -[\d.]+ LUFS, peaking at -?[\d.]+ dBFS/, prompt)
    end
  end

  test "a pure tone and speech are told apart by texture" do
    analyze_feed_at "tone.m4a"
    analyze_feed_at "standup.m4a"

    Tenant.switch(@tenant) do
      tone = steps_at("tone.m4a").dig("signal", "result")
      speech = steps_at("standup.m4a").dig("signal", "result")

      assert_operator tone["flatness"], :<, speech["flatness"]
    end
  end

  test "a transcript wanted after the recording was read asks the machine for its sound again" do
    analyze_feed_at "standup.m4a"
    first = FakeLink.asked.size

    Tenant.switch(@tenant) { assert_equal [ "transcript" ], FakeLink.asked.last.args["skip"] }

    listening!.transcribes([ 0.4, "Morning, everyone." ])
    analyze_feed_at "standup.m4a"

    assert_equal first + 1, FakeLink.asked.size
    assert_nil FakeLink.asked.last.args["skip"]
    Tenant.switch(@tenant) { assert_equal "[00:00:00] Morning, everyone.", steps_at("standup.m4a").dig("transcript", "result") }

    analyze_feed_at "standup.m4a"
    assert_equal first + 1, FakeLink.asked.size, "a transcript already held needs no second read"
  end

  test "a file with no sound in it is not measured" do
    @resource.client.put_object(
      bucket: @bucket, key: "silent.mp4",
      body: File.binread(Rails.root.join("test/fixtures/files/silent.mp4"))
    )
    Tenant.switch(@tenant) { SyncResourceJob.perform_now(@tenant.id, @resource.id) }

    analyze_feed_at "silent.mp4"

    Tenant.switch(@tenant) { assert_not steps_at("silent.mp4").key?("signal") }
  end

  test "a recording read from the Voice Memos app keeps the transcript it carries, and the transcriber is not asked" do
    server = listening!
    memo = { "title" => "Garden plan for the spring", "folder" => "Garden", "recorded_at" => "2026-12-13T09:14:22Z",
             "duration" => 156.4, "deleted" => false }
    FakeLink.script = lambda do |*|
      FakeLink.extracted(
        { "probe" => { "duration" => 156.4, "title" => "Garden plan for the spring", "date" => "2026-12-13T09:14:22Z",
                       "streams" => [ { "type" => "audio", "codec" => "aac", "channels" => 1 } ] },
          "memo" => memo,
          "transcript" => { result: "[00:00:00] Okay, garden plan.\n[00:00:05] Order seed.", digest: Recording::SPOKEN } },
        extractor: "media"
      )
    end

    analyze_feed_at "standup.m4a"
    asked = FakeLink.asked.size

    Tenant.switch(@tenant) do
      steps = steps_at("standup.m4a")
      feed = feed_at("standup.m4a")

      assert_equal "[00:00:00] Okay, garden plan.\n[00:00:05] Order seed.", steps.dig("transcript", "result")
      assert_equal Recording::SPOKEN, steps.dig("transcript", "digest")
      assert_empty server.heard, "a transcript the file carries is not transcribed again"
      assert_equal memo, steps.dig("memo", "result")
      assert_includes feed.tags.map(&:key), "voice memo"
      assert_match(/transcript : the recording carries its own transcript/, Analysis.newest_first.first.logs)

      recording = Recording.of(feed)
      assert_equal 156.4, recording.duration
      assert_equal Time.zone.parse("2026-12-13T09:14:22Z"), recording.recorded_at
      assert_equal "Garden", recording.folder
      assert recording.memo
      assert_not recording.deleted

      analyzer = Analyzer::Media.new(feed, analysis: feed.analysis)
      assert_match(/Voice memo from the Voice Memos app in the folder Garden\./, analyzer.summary_prompt)
      assert_not analyzer.wants_files?, "the machine's sound is not wanted when the words are already here"
    end

    analyze_feed_at "standup.m4a"
    assert_equal asked, FakeLink.asked.size, "a carried transcript is never reason to read the file again"
  end

  test "a recording with no memo step is a plain recording" do
    analyze_feed_at "tone.m4a"

    Tenant.switch(@tenant) do
      recording = Recording.of(feed_at("tone.m4a"))

      assert_in_delta 1.0, recording.duration, 0.2
      assert_nil recording.transcript
      assert_not recording.memo
      assert_nil Recording.of(Feed.tag!("tone")), "a tag is no recording"
    end
  end

  private

    def listening!
      server = FakeModelServer.current.reset!
      ENV["XIXO_INFERENCE_ORIGINS"] = server.origin
      Tenant.switch(@tenant) do
        Resource::OpenaiCompatible.create!(key: "whisper",
                                           details: { "base_url" => server.base_url,
                                                      "models" => { "transcription" => "whisper-1" } })
      end
      server
    end
end
