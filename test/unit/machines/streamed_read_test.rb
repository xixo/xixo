require "test_helper"
require_relative "../../support/machines"
require_relative "../../support/fake_links"

class StreamedReadTest < ActiveSupport::TestCase
  include Machines

  self.use_transactional_tests = false

  FOLDER = "/srv/media".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "stream-#{SecureRandom.hex(4)}", name: "Stream")
    @machine = machine_on(@tenant, key: "media", folders: [ FOLDER ])
    @clip = SecureRandom.random_bytes(Resource::Machine::MOST_CHUNKED * 2 + 777)
    @links = FakeLinks.new(@tenant, { @machine.id => { FOLDER => {
      "clip.mp4" => FakeLinks::Held.new(@clip.dup, Time.utc(2026, 1, 2)),
      "note.txt" => FakeLinks::Held.new("a note".b, Time.utc(2026, 1, 2))
    } } }).start

    Tenant.switch(@tenant) do
      @folder = Resource::Filesystem.create!(key: "media", details: { "folder" => FOLDER }, via: @machine)
      @reference = create_feed(mime: "video/mp4", resource: @folder, locator_key: "clip.mp4",
                               locator: { "path" => "clip.mp4", "size" => @clip.bytesize }).references.first
    end
  end

  def cancelled
    ActionCable.server.pubsub.broadcasts(LinkChannel.broadcasting_for(@machine)).map { |raw| JSON.parse(raw)["cancel"] }.compact
  end

  teardown do
    @links&.stop
    Tenant.switch(@tenant) do
      [ Reference, Feed, LinkChunk, LinkExchange, Resource ].each(&:delete_all)
    end
    @tenant.destroy!
  end

  test "a file streams whole from its machine, chunk by chunk, and leaves nothing behind" do
    Tenant.switch(@tenant) do
      parts = @reference.content.to_a

      assert_operator parts.size, :>, 1
      assert_equal @clip, parts.join
      assert_equal [ [ "media", "read", { "folder" => FOLDER, "path" => "clip.mp4" } ] ], @links.verbs
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end

  test "a player's range asks the machine for only that part" do
    Tenant.switch(@tenant) do
      offset = Resource::Machine::MOST_CHUNKED + 5

      assert_equal @clip.byteslice(offset, 1000), @reference.content(offset: offset, length: 1000).to_a.join
      assert_equal [ [ "media", "read", { "folder" => FOLDER, "path" => "clip.mp4", "offset" => offset, "length" => 1000 } ] ],
                   @links.verbs
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end

  test "a read the machine never heard is asked again, and still streams" do
    @links.deaf_to = 1

    Tenant.switch(@tenant) do
      held = @reference.content
      held.instance_variable_get(:@machine).define_singleton_method(:asked_again_after) { 0.2.seconds }

      assert_equal @clip, held.to_a.join
      assert_equal 2, @links.verbs.size
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end

  test "a file the machine does not have is refused, and the question is cleared" do
    Tenant.switch(@tenant) do
      gone = create_feed(mime: "text/plain", resource: @folder, locator_key: "gone.txt", locator: { "path" => "gone.txt" }).references.first

      error = assert_raises(Resource::Failed) { gone.content.to_a }

      assert_match(/no such file/, error.message)
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end

  test "a part of a video streams as it is cut, and leaves nothing behind" do
    Tenant.switch(@tenant) do
      part = Segments::Part.new(@folder.cut({ "path" => "clip.mp4" }, from: 0, to: 8, audio: "copy", track: 1), missing: "nothing")
      sent = []
      part.each { |bytes| sent << bytes }

      assert_operator sent.size, :>, 1
      assert_equal @clip, sent.join
      assert_equal [ "media", "cut", { "folder" => FOLDER, "path" => "clip.mp4", "from" => 0.0, "to" => 8.0, "audio" => "copy", "track" => 1 } ],
                   @links.verbs.last
      assert_equal 0, LinkExchange.count + LinkChunk.count
      assert_empty cancelled
    end
  end

  test "a part the player stops reading is cancelled on the machine" do
    Tenant.switch(@tenant) do
      part = Segments::Part.new(@folder.cut({ "path" => "clip.mp4" }, from: 0, to: 8, audio: "copy"), missing: "nothing")
      request = LinkExchange.sole.request

      assert_raises(IOError) { part.each { raise IOError, "the player went away" } }

      assert_equal 0, LinkExchange.count
      assert_equal [ request ], cancelled
    end
  end

  test "a part the machine refuses, or sends nothing for, fails before anything is sent" do
    Tenant.switch(@tenant) do
      error = assert_raises(Resource::Failed) do
        Segments::Part.new(@folder.cut({ "path" => "gone.mkv" }, from: 0, to: 8, audio: "copy"), missing: "nothing")
      end
      assert_match(/no such file/, error.message)

      @links.files(@machine, FOLDER)["empty.mkv"] = FakeLinks::Held.new("".b, Time.utc(2026, 1, 2))
      error = assert_raises(Resource::Failed) do
        Segments::Part.new(@folder.cut({ "path" => "empty.mkv" }, from: 0, to: 8, audio: "copy"), missing: "xixo link sent nothing")
      end
      assert_equal "xixo link sent nothing", error.message
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end

  test "a stream names only paths inside the folder" do
    Tenant.switch(@tenant) do
      assert_raises(Resource::Failed) { @folder.stream({ "path" => "../../etc/shadow" }) }
      assert_empty @links.verbs
    end
  end

  test "a page arrives whole through its machine, and leaves nothing behind" do
    body = SecureRandom.random_bytes(Resource::Machine::MOST_CHUNKED + 99)
    @links.pages = { "http://router.home/" => [ 200, { "content-type" => [ "image/png" ], "vary" => %w[a b] }, body ] }

    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.deep_merge("machine" => { "internet" => true }, "plan" => { "internet" => true }))
      page = @machine.page("http://router.home/", headers: { "Accept" => "*/*" })

      assert_equal [ 200, "image/png", "a, b", body ], [ page.status, page.type, page.headers["vary"], page.body ]
      assert_match(/no such host/, assert_raises(Resource::Failed) { @machine.page("http://gone.home/") }.message)
      assert_equal 0, LinkExchange.count + LinkChunk.count
    end
  end
end
