require "test_helper"
require_relative "../../support/machines"

module RelayingMachine
  class << self
    attr_accessor :script
  end

  def ask(verb, args = {}, within: nil)
    return super(verb, args, **{ within: within }.compact) if RelayingMachine.script.nil?

    RelayingMachine.script.call(verb.to_s, args.to_h.deep_stringify_keys)
  end
end

Resource::Machine.prepend(RelayingMachine)

class ModelRelayTest < ActiveSupport::TestCase
  include Machines

  MODELS = { "data" => [ { "id" => "qwen3:8b" } ] }.to_json

  setup do
    @tenant = Tenant.create!(subdomain: "relay-#{SecureRandom.hex(4)}", name: "Relay")
    @machine = machine_on(@tenant, key: "studio")
    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge(
        "services" => [ { "kind" => "ollama", "port" => 11434 } ],
        "details" => { "services" => [ { "kind" => "ollama", "port" => 11434 } ] }
      )))
    end
    @asked = []
    missing = { "status" => 404, "content_type" => "application/json", "body" => "{}" }
    @answers = { "/api/show" => missing, "/api/v0/models" => missing }
    RelayingMachine.script = lambda do |verb, args|
      @asked << [ verb, args ]
      raise "asked #{verb}" unless verb == "relay"

      @answers.fetch(args["path"]) { raise "asked #{args['path']}" }
    end
  end

  teardown do
    RelayingMachine.script = nil
  end

  test "a model server at a linked machine's address is asked through xixo link on it" do
    @answers["/v1/models"] = { "status" => 200, "content_type" => "application/json", "body" => MODELS }

    Tenant.switch(@tenant) do
      server = server_at("http://127.0.0.1:11434/v1", { "fast" => "qwen3:8b" })

      assert_equal @machine, server.relayed_by
      assert server.answers!
    end

    assert_equal [ "relay", { "port" => 11434, "method" => "GET", "path" => "/v1/models", "within" => 120 } ], @asked.first
    assert_equal [ "/api/show", "/api/v0/models" ], @asked.drop(1).map { |_, args| args["path"] }.uniq
  end

  test "a server added through the machine itself is asked on the machine's own loopback" do
    @answers["/v1/chat/completions"] = {
      "status" => 200, "content_type" => "text/event-stream",
      "body" => "data: #{{ choices: [ { delta: { content: '{"ok":true}' } } ] }.to_json}\n\ndata: [DONE]\n\n"
    }

    Tenant.switch(@tenant) do
      server = server_at("http://127.0.0.1:11434/v1", { "fast" => "qwen3:8b" }, via: @machine)

      assert_equal "{\"ok\":true}", server.send(:ask, "say ok", "qwen3:8b", [])
    end

    verb, args = @asked.last
    assert_equal "relay", verb
    assert_equal [ 11434, "POST", "/v1/chat/completions" ], args.values_at("port", "method", "path")
    assert_equal "qwen3:8b", JSON.parse(args["body"])["model"]
  end

  test "a server with only embedding models says what to do, in plain words" do
    @answers["/v1/models"] = { "status" => 200, "content_type" => "application/json",
                               "body" => { data: [ { id: "nomic-embed-text" } ] }.to_json }

    Tenant.switch(@tenant) do
      error = assert_raises(Resource::Unusable) { server_at("http://127.0.0.1:11434/v1", {}).answers! }

      assert_no_match(/details|—/, error.message)
      assert_match(/Download one in it/, error.message)
    end
  end

  test "the server shows its machine is offline instead of not working" do
    Tenant.switch(@tenant) do
      server = server_at("http://127.0.0.1:11434/v1", { "fast" => "qwen3:8b" })
      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge("connected" => false)))

      assert_not server.check
      assert server.reload.offline?
      assert_nil server.check_error
    end

    assert_empty @asked
  end

  test "an error page from the model server is a failure, and an old xixo link is told to update" do
    Tenant.switch(@tenant) do
      server = server_at("http://127.0.0.1:11434/v1", { "fast" => "qwen3:8b" })

      @answers["/v1/models"] = { "status" => 503, "content_type" => "text/plain", "body" => "loading" }
      assert_raises(Resource::Failed) { server.answers! }

      RelayingMachine.script = ->(*) { raise Resource::Machine::Refusal, "studio: xixo link said xixo link does not know the verb \"relay\"" }
      error = assert_raises(Resource::Unusable) { server.answers! }
      assert_match(/update xixo link on studio/, error.message)
    end
  end

  test "audio for a transcription is held for xixo link to fetch, and the form goes to the server's transcription path" do
    answered = { "text" => "hello there", "segments" => [ { "start" => 0.0, "text" => "hello there" }, { "start" => 2.5, "text" => "again" } ] }
    @answers["/v1/audio/transcriptions"] = { "status" => 200, "content_type" => "application/json", "body" => answered.to_json }

    answering = RelayingMachine.script
    fetched = nil
    RelayingMachine.script = lambda do |verb, args|
      fetched = fetched_as_the_link_would(args["upload"]) if args["upload"]
      answering.call(verb, args)
    end

    Tenant.switch(@tenant) do
      listening = server_at("http://127.0.0.1:11441/v1", { "transcription" => "ggml-small-q8_0.bin" }, key: "whisper-studio")

      assert_equal "[00:01:00] hello there\n[00:01:02] again", listening.transcribe(Resource::OpenaiCompatible.silence, from: 60)
      assert_equal 0, LinkExchange.count, "the form is cleared once the model server has answered"

      verb, args = @asked.sole
      assert_equal "relay", verb
      assert_equal [ 11_441, "POST", "/v1/audio/transcriptions", 900 ], args.values_at("port", "method", "path", "within")
      assert_nil args["body"], "the form never rides the stream"
      assert_match(/\Amultipart\/form-data; boundary=\h{32}\z/, args["content_type"])

      received, body = fetched
      assert_equal args["size"], received
      boundary = args["content_type"][/boundary=(\h+)/, 1]
      assert_includes body, "--#{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"heard.wav\"\r\nContent-Type: audio/wav\r\n\r\nRIFF"
      assert_includes body, "name=\"model\"\r\n\r\nggml-small-q8_0.bin\r\n"
      assert_includes body, "name=\"response_format\"\r\n\r\nverbose_json\r\n"
      assert body.end_with?("--#{boundary}--\r\n")
      assert_equal args["size"], body.bytesize

      assert listening.check!
    end
  end

  test "an older xixo link that cannot take an upload for a model server is told to update" do
    RelayingMachine.script = ->(*) { raise Resource::Machine::Refusal, "studio: xixo link said the request's args do not fit: json: unknown field \"upload\"" }

    Tenant.switch(@tenant) do
      listening = server_at("http://127.0.0.1:11441/v1", { "transcription" => "ggml-small-q8_0.bin" }, key: "whisper-studio")
      error = assert_raises(Resource::Unusable) { listening.transcribe(Resource::OpenaiCompatible.silence) }
      assert_match(/update xixo link on studio/, error.message)
    end
  end

  test "servers on two machines share a role when they serve the same model for it, and only while both can answer" do
    Tenant.switch(@tenant) do
      tower = machine_on(@tenant, key: "tower")
      tower.update!(details: tower.details.merge("machine" => tower.machine.merge("services" => [ { "kind" => "ollama", "port" => 11434 } ],
                                                                                  "details" => @machine.machine["details"])))
      first = server_at("http://127.0.0.1:11434/v1", { "smart" => "qwen3:8b", "fast" => "large" })
      second = server_at("http://127.0.0.1:11434/v1", { "smart" => "qwen3:8b", "fast" => "small" }, key: "ollama-tower", via: tower)
      hosted = server_at("http://10.9.9.9:11434/v1", { "smart" => "qwen3:8b" }, key: "hosted", via: nil)

      assert_equal [ first, second ], Resource.sharing_role(:smart)
      assert_not_includes Resource.sharing_role(:smart), hosted
      assert_equal [ first ], Resource.sharing_role(:fast)
      assert_equal [ first, second, first ], [ 4, 5, 6 ].map { |turn| Analyzer.sharing(:smart, first, turn) }

      tower.update!(details: tower.details.merge("machine" => tower.machine.merge("connected" => false)))

      assert_equal [ first ], Resource.sharing_role(:smart)
      assert_equal [], Resource.sharing_role(:vision)
    end
  end

  test "a request that fails on a machine that shares the work is asked again on the first one" do
    asked = []
    answer = Analyzer.inferring_shared("tower", "studio") do |backend|
      asked << backend
      raise Resource::Unreachable, "no answer" if backend == "tower"

      "described"
    end

    assert_equal "described", answer
    assert_equal %w[tower studio], asked
    assert_raises(Analyzer::Unanswered) do
      Analyzer.inferring_shared("studio", "studio") { raise Resource::Unreachable, "no answer" }
    end
  end

  test "a server on no linked machine still dials directly" do
    Tenant.switch(@tenant) do
      assert_nil server_at("http://10.9.9.9:11434/v1", { "fast" => "qwen3:8b" }, key: "elsewhere", via: nil).relayed_by
    end
  end

  private

    def fetched_as_the_link_would(upload)
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Tenant.switch(@tenant) do
            held = LinkExchange.taken!(Resource::Machine.find(@machine.id), upload)
            body = +"".b
            LinkExchange::Sending.new(held).each { |bytes| body << bytes }
            [ held.received, body ]
          end
        end
      end.value
    end

    def server_at(base_url, models, key: "ollama-studio", via: @machine)
      Resource::OpenaiCompatible.find_by(key: key) ||
        Resource::OpenaiCompatible.create!(key: key, name: key, via: via,
                                           details: { "base_url" => base_url, "models" => models })
    end
end
