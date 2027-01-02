require "test_helper"
require_relative "../../support/machines"
require_relative "../../support/problems"

class LinkChannelTest < ActionCable::Channel::TestCase
  include ActiveJob::TestHelper
  include Machines
  include Problems

  tests LinkChannel

  HELLO = {
    "version" => "0.2.0", "os" => "linux", "arch" => "arm64", "hostname" => "box",
    "folders" => [ "/srv/media", "/srv/photos" ],
    "details" => { "readers" => %w[pdf text], "services" => [ { "kind" => "ollama", "port" => 11_434 } ] }
  }.freeze

  HEALTH = {
    "uptime" => 3600.5, "load" => [ 0.1, 0.2, 0.3 ], "memory" => { "total" => 8_000_000_000, "available" => 4_000_000_000 },
    "disks" => [ { "path" => "/srv/media", "total" => 1_000_000, "free" => 500_000 } ]
  }.freeze

  setup do
    @tenant = Tenant.create!(subdomain: "links-#{SecureRandom.hex(4)}", name: "Links")
    @machine = machine_on(@tenant, connected: false)
  end

  test "only a machine subscribes, and it hears its own stream" do
    stub_connection(tenant: @tenant, grant: nil, machine: nil)
    subscribe
    assert subscription.rejected?

    connected
    assert subscription.confirmed?
    assert_has_stream_for @machine
  end

  test "a person's socket cannot join the GraphQL channel as a machine, nor a machine's the GraphQL one" do
    stub_connection(tenant: @tenant, grant: nil, machine: @machine, client_id: @machine.client_id)
    subscription = GraphqlChannel.new(connection, "{}", { "channel" => "GraphqlChannel" })
    subscription.subscribe_to_channel

    assert subscription.send(:subscription_rejected?)
  end

  test "hello records the machine and brings it online, and health is kept beside it" do
    Tenant.switch(@tenant) { @machine.update_columns(offline_host: "box", offline_last_seen_at: 1.day.ago) }
    connected

    perform :hello, HELLO.merge("hostname" => "box\u0007", "folders" => [ "/srv/media", "relative", "/srv/../etc", 5 ],
                                "details" => HELLO["details"].merge("services" => HELLO["details"]["services"] + [ { "kind" => "sshd", "port" => 22 } ]))
    perform :health, HEALTH.merge("load" => [ 0.1, "high", -1 ])

    held = fresh
    assert held.connected?
    assert_not held.offline?
    assert_equal "box", held.machine["hostname"]
    assert_equal [ "/srv/media" ], held.offered_folders
    assert_equal [ "ollama" ], held.machine["services"].map { |service| service["kind"] }
    assert_equal [ 0.1, nil, nil ], held.machine.dig("health", "load")
    assert_equal 8_000_000_000, held.machine.dig("health", "memory", "total")
  end

  test "hello says whether the machine cuts a video into parts, and only a plain true counts" do
    connected

    perform :hello, HELLO.merge("cuts" => true)
    assert fresh.cuts?

    perform :hello, HELLO.merge("cuts" => "yes")
    assert_not fresh.cuts?

    perform :hello, HELLO
    assert_not fresh.cuts?
  end

  test "hello says whether the machine converts a picture to H.264, and only a plain true counts" do
    connected

    perform :hello, HELLO.merge("converts" => true)
    assert fresh.converts?

    perform :hello, HELLO.merge("converts" => "yes")
    assert_not fresh.converts?

    perform :hello, HELLO
    assert_not fresh.converts?
  end

  test "hello says whether the machine cuts a video at smaller sizes, and only a plain true counts" do
    connected

    perform :hello, HELLO.merge("sizes" => true)
    assert fresh.sizes?

    perform :hello, HELLO.merge("sizes" => "yes")
    assert_not fresh.sizes?

    perform :hello, HELLO
    assert_not fresh.sizes?
  end

  test "hello and health carry the machine's warnings and whether it lends, kept plain and few" do
    connected

    perform :hello, HELLO.merge("warnings" => [ "may not read /srv/photos\u0007\nat all", 7, "x" * 900 ] + Array.new(30) { |index| "w#{index}" },
                                "lend" => true)

    held = fresh
    assert_equal "may not read /srv/photos at all", held.warnings.first
    assert_equal 500, held.warnings.second.size
    assert_equal 16, held.warnings.size
    assert_equal %w[pdf text], held.extractors
    assert held.lends?

    perform :hello, HELLO.merge("lend" => false)
    assert_not fresh.lends?

    perform :health, HEALTH.merge("warnings" => [ "the shared folder /srv/photos does not exist" ])
    assert_equal [ "the shared folder /srv/photos does not exist" ], fresh.warnings

    perform :health, HEALTH
    assert_empty fresh.warnings
  end

  test "a change names the paths of a folder looked at again, and an overflow walks the whole folder" do
    connected
    perform :hello, HELLO
    media, unscheduled = Tenant.switch(@tenant) do
      Resource::Filesystem.create!(key: "never-walked", details: { "folder" => "/srv/media" }, via: @machine, sync_interval: 3600,
                                   for_operators: true)
      [
        Resource::Filesystem.create!(key: "media", details: { "folder" => "/srv/media" }, via: @machine, sync_interval: 3600,
                                     walked_at: 1.day.ago, for_operators: true),
        Resource::Filesystem.create!(key: "unscheduled", details: { "folder" => "/srv/media" }, via: @machine, walked_at: 1.day.ago,
                                     for_operators: true)
      ]
    end

    perform :changed, "folder" => "/srv/media", "paths" => [ "a/b.txt", "../etc/passwd", "/etc/passwd", "a//c", 5, "a/b.txt" ]

    assert_equal [ [ @tenant.id, media.id, [ "a/b.txt" ] ], [ @tenant.id, unscheduled.id, [ "a/b.txt" ] ] ].sort,
                 enqueued_jobs.select { |job| job["job_class"] == "SyncPathsJob" }.map { |job| ActiveJob::Arguments.deserialize(job["arguments"]) }.sort

    assert_no_enqueued_jobs(only: [ SyncPathsJob, SyncResourceJob ]) do
      perform :changed, "folder" => "/etc", "paths" => [ "passwd" ]
      perform :changed, "folder" => "/srv/media", "paths" => "a/b.txt"
    end

    assert_enqueued_with(job: SyncResourceJob) do
      perform :changed, "folder" => "/srv/media", "paths" => [], "overflow" => true
    end
  end

  test "leaving takes the machine offline, unless a newer connection took its place" do
    connected
    perform :hello, HELLO
    newer = LinkChannel.new(connection, "{}", { "channel" => "LinkChannel" })
    newer.subscribe_to_channel
    newer.perform_action("action" => "hello", **HELLO)

    unsubscribe
    assert fresh.connected?

    newer.unsubscribe_from_channel
    held = fresh
    assert_not held.connected?
    assert held.offline?
    assert_equal "box", held.offline_host
  end

  test "a question goes out on the machine's stream and its reply comes back" do
    connected
    perform :hello, HELLO

    answered = asking(fresh) do |asked|
      assert_equal "list", asked["verb"]
      assert_equal({ "folder" => "/srv/media" }, asked["args"])
      perform :reply, "request" => asked["request"], "ok" => true, "result" => { "entries" => [] }
    end
    answered = Tenant.switch(@tenant) { answered.ask("list", { "folder" => "/srv/media" }) }

    assert_equal({ "entries" => [] }, answered)
    assert_equal 0, Tenant.switch(@tenant) { LinkExchange.count }
  end

  test "an answer that holds zero bytes is kept without them" do
    connected
    perform :hello, HELLO

    machine = asking(fresh) do |asked|
      perform :reply, "request" => asked["request"], "ok" => true,
                      "result" => { "steps" => { "text" => { "result" => "\u0000\u0005Mac OS X\u0000" } }, "na\u0000me" => [ "\u0000a", 741, nil, true ] }
    end
    answered = Tenant.switch(@tenant) { machine.ask("extract", {}, within: 2.seconds) }

    assert_equal({ "steps" => { "text" => { "result" => "\u0005Mac OS X" } }, "name" => [ "a", 741, nil, true ] }, answered)
  end

  test "an answer xixo cannot keep ends the wait at once" do
    connected
    perform :hello, HELLO

    machine = asking(fresh) do |asked|
      LinkExchange.class_eval do
        alias_method :settled_before, :settle!
        define_method(:settle!) do |open, **columns|
          raise ActiveRecord::StatementInvalid, "refused" if columns[:status] == "answered"

          settled_before(open, **columns)
        end
      end
      perform :reply, "request" => asked["request"], "ok" => true, "result" => { "a" => 1 }
    end

    error = assert_raises(Resource::Machine::Refusal) { Tenant.switch(@tenant) { machine.ask("extract", {}, within: 2.seconds) } }
    assert_match(/could not keep the answer/, error.message)
  ensure
    LinkExchange.class_eval do
      alias_method :settle!, :settled_before
      remove_method :settled_before
      private :settle!
    end
  end

  test "a refusal comes back as a failure" do
    connected
    perform :hello, HELLO

    machine = asking(fresh) { |asked| perform :reply, "request" => asked["request"], "ok" => false, "error" => "no such file" }

    error = assert_raises(Resource::Failed) { Tenant.switch(@tenant) { machine.ask("read", {}) } }
    assert_match(/no such file/, error.message)
  end

  test "an error while a machine's message is read is reported" do
    with_problems do
      error = raised(RuntimeError.new("lost"))
      connection = ApplicationCable::Connection.allocate
      assert connection.rescue_with_handler(error)

      assert_equal [ [ "RuntimeError", "application.action_cable" ] ], reports.map { |held| held.values_at("error_class", "source") }
    end
  end

  test "a question nobody answers fails at its deadline" do
    connected
    perform :hello, HELLO

    error = assert_raises(Resource::Failed) { Tenant.switch(@tenant) { fresh.ask("health", {}, within: 0.2.seconds) } }
    assert_match(/did not answer health/, error.message)
  end

  test "a question carries its deadline, and xixo tells the link to stop one nobody answers in time" do
    connected
    perform :hello, HELLO
    machine = fresh

    assert_raises(Resource::Failed) do
      Tenant.switch(@tenant) { machine.ask("hash", { "folder" => "/srv/media", "path" => "a.mkv" }, within: 0.2.seconds) }
    end

    sent = told(machine)
    asked = sent.find { |message| message["verb"] == "hash" }
    assert_in_delta 0.2, asked["within"]
    assert_equal({ "cancel" => asked["request"] }, sent.last)
  end

  test "an answered or refused question sends no cancel" do
    connected
    perform :hello, HELLO

    machine = asking(fresh) { |asked| perform :reply, "request" => asked["request"], "ok" => true, "result" => {} }
    Tenant.switch(@tenant) { machine.ask("health") }

    machine = asking(fresh) { |asked| perform :reply, "request" => asked["request"], "ok" => false, "error" => "no such file" }
    assert_raises(Resource::Failed) { Tenant.switch(@tenant) { machine.ask("hash", { "folder" => "/srv/media", "path" => "gone" }) } }

    assert_empty told(fresh).select { |message| message.key?("cancel") }
  end

  test "a long wait for an answer polls less and less often, down to twice a second" do
    connected
    perform :hello, HELLO
    machine = fresh
    pauses = []
    machine.define_singleton_method(:sleep) do |pause|
      pauses << pause
      raise IOError, "waited long enough" if pauses.size >= 12
    end

    assert_raises(IOError) { Tenant.switch(@tenant) { machine.ask("health", {}, within: 5.minutes) } }

    assert_equal Resource::Machine::POLLED_EVERY, pauses.first
    assert_equal pauses.sort, pauses
    assert_equal Resource::Machine::MOST_POLLED_EVERY, pauses.last
  end

  test "a wait that ends early tells the link to stop the question" do
    connected
    perform :hello, HELLO
    machine = fresh
    machine.define_singleton_method(:waiting) { raise IOError, "the job was stopped" }

    assert_raises(IOError) { Tenant.switch(@tenant) { machine.ask("extract", { "source" => { "folder" => "/srv/media", "path" => "film.mkv" } }) } }

    sent = told(machine)
    asked = sent.find { |message| message["verb"] == "extract" }
    assert_equal({ "cancel" => asked["request"] }, sent.last)
    assert_equal 0, Tenant.switch(@tenant) { LinkExchange.count }
  end

  test "a question that waits for a start is let go when the link never begins it" do
    connected
    perform :hello, HELLO.merge("starts" => true)
    machine = fresh

    error = assert_raises(Resource::Machine::NotStarted) do
      Tenant.switch(@tenant) { machine.exchanged("extract", {}, within: 5.seconds, started_within: 0.2.seconds, &:result) }
    end

    assert_match(/did not start extract in 0.2 seconds/, error.message)
    sent = told(machine)
    assert_equal({ "cancel" => sent.find { |message| message["verb"] == "extract" }["request"] }, sent.last)
    assert_equal 0, Tenant.switch(@tenant) { LinkExchange.count }
  end

  test "a question the link has not begun is asked again, by the same id, before xixo lets it go" do
    connected
    perform :hello, HELLO.merge("starts" => true)
    machine = fresh
    machine.define_singleton_method(:asked_again_after) { 0.1.seconds }

    assert_raises(Resource::Machine::NotStarted) do
      Tenant.switch(@tenant) { machine.exchanged("extract", { "a" => 1 }, within: 5.seconds, started_within: 0.35.seconds, &:result) }
    end

    asked = told(machine).select { |message| message["verb"] == "extract" }
    assert_operator asked.size, :>=, 2
    assert_equal 1, asked.map { |message| message["request"] }.uniq.size
    assert_equal [ { "a" => 1 } ], asked.map { |message| message["args"] }.uniq
  end

  test "a question the link has begun is not asked again" do
    connected
    perform :hello, HELLO.merge("starts" => true)
    machine = fresh
    machine.define_singleton_method(:asked_again_after) { 0.05.seconds }

    begun = asking(machine) { |asked| perform :started, "request" => asked["request"] }
    assert_raises(Resource::Unreachable) do
      Tenant.switch(@tenant) { begun.exchanged("extract", {}, within: 0.3.seconds, started_within: 0.1.seconds, &:result) }
    end

    assert_equal 1, told(machine).count { |message| message["verb"] == "extract" }
  end

  test "a question the link has begun gets its whole time from that start" do
    connected
    perform :hello, HELLO.merge("starts" => true)

    machine = asking(fresh) { |asked| perform :started, "request" => asked["request"] }
    error = assert_raises(Resource::Unreachable) do
      Tenant.switch(@tenant) { machine.exchanged("extract", {}, within: 0.3.seconds, started_within: 0.1.seconds, &:result) }
    end

    assert_not_kind_of Resource::Machine::NotStarted, error
    assert_match(/did not answer extract in 0.3 seconds/, error.message)
  end

  test "a link that does not announce starts is given its whole time without one" do
    connected
    perform :hello, HELLO

    error = assert_raises(Resource::Unreachable) do
      Tenant.switch(@tenant) { fresh.exchanged("extract", {}, within: 0.2.seconds, started_within: 0.05.seconds, &:result) }
    end

    assert_not_kind_of Resource::Machine::NotStarted, error
    assert_match(/did not answer extract/, error.message)
  end

  test "a machine that is not connected is not asked" do
    assert_raises(Resource::Offline) { Tenant.switch(@tenant) { fresh.ask("health") } }
  end

  test "a reply to another machine's question is ignored" do
    other = machine_on(@tenant, key: "other", connected: true)
    connected
    perform :hello, HELLO

    exchange = Tenant.switch(@tenant) { LinkExchange.create!(resource: other, request: SecureRandom.uuid, verb: "health") }
    perform :reply, "request" => exchange.request, "ok" => true, "result" => { "stolen" => true }

    assert_equal "asked", Tenant.switch(@tenant) { exchange.reload.status }
  end

  test "a read gathers chunks in order however they arrive" do
    connected
    perform :hello, HELLO
    body = SecureRandom.random_bytes(700)
    parts = [ body[0, 300], body[300, 300], body[600, 100] ]

    machine = asking(fresh) do |asked|
      perform :reply, "request" => asked["request"], "ok" => true, "result" => { "size" => body.bytesize }
      [ 2, 0, 1 ].each do |seq|
        perform :chunk, "request" => asked["request"], "seq" => seq, "data" => Base64.strict_encode64(parts[seq])
      end
    end

    file = Tenant.switch(@tenant) { machine.read("/srv/media", "a/b.bin") }
    assert_equal body, file.read
    assert_equal 0, Tenant.switch(@tenant) { LinkChunk.count }
  ensure
    file&.close!
  end

  test "git's output reaches xixo in chunks" do
    connected
    perform :hello, HELLO.merge("git" => true)
    body = "refs/heads/main\n" * 40
    repository = Tenant.switch(@tenant) { Resource::Repository.create!(key: "notes", via: fresh) }

    machine = asking(fresh) do |asked|
      assert_equal({ "do" => "run", "args" => %w[for-each-ref], "repository" => repository.id.to_s }, asked["args"])
      perform :chunk, "request" => asked["request"], "seq" => 0, "data" => Base64.strict_encode64(body)
      perform :reply, "request" => asked["request"], "ok" => true, "result" => { "size" => body.bytesize }
    end

    file = Tenant.switch(@tenant) { machine.git(repository.id, { "do" => "run", "args" => %w[for-each-ref] }) }
    assert_equal body, file.read
  ensure
    file&.close!
  end

  test "a chunk that is not base64 or is too large refuses the read" do
    connected
    perform :hello, HELLO

    machine = asking(fresh) do |asked|
      perform :reply, "request" => asked["request"], "ok" => true, "result" => { "size" => 10 }
      perform :chunk, "request" => asked["request"], "seq" => 0, "data" => "not base64!"
      perform :chunk, "request" => asked["request"], "seq" => 1,
                      "data" => Base64.strict_encode64("x" * (Resource::Machine::MOST_CHUNKED + 1))
    end

    assert_raises(Resource::Failed) { Tenant.switch(@tenant) { machine.read("/srv/media", "big.bin") } }
  end

  test "hello attaches the model server the machine found when its plan runs models, and wants no part" do
    connected
    stream = LinkChannel.broadcasting_for(@machine)

    perform :hello, HELLO

    assert_equal [ { "parts" => {} } ], ActionCable.server.pubsub.broadcasts(stream).map { |held| JSON.parse(held) }
    Tenant.switch(@tenant) do
      attached = Resource::OpenaiCompatible.find_by!(key: "ollama-box")
      assert_equal [ @machine.id, "Ollama on box", "http://127.0.0.1:11434/v1" ], [ attached.via_id, attached.name, attached.details["base_url"] ]
      assert attached.default_inference?
      assert_equal %w[catalog extract models], fresh.plan.select(&:on).map(&:key)
    end

    perform :hello, HELLO
    Tenant.switch(@tenant) { assert_equal 1, Resource::OpenaiCompatible.where(via_id: @machine.id).count }

    Tenant.switch(@tenant) { fresh.set_plan!("models", false) }
    perform :hello, HELLO.merge("details" => HELLO["details"].merge("services" => [ { "kind" => "lmstudio", "port" => 1234 } ]))
    Tenant.switch(@tenant) { assert_equal 1, Resource::OpenaiCompatible.where(via_id: @machine.id).count }
  end

  test "hello keeps the GPU memory xixo learned when it approved the machine, since the service cannot measure it" do
    connected
    gpu = { "maker" => "NVIDIA", "model" => "NVIDIA GeForce GTX 1070", "memory" => 8_589_934_592, "driver" => "580.178.04" }
    Tenant.switch(@tenant) { @machine.update!(details: @machine.details.merge("about" => { "gpus" => [ gpu ] })) }

    perform :hello, HELLO.merge("details" => { "readers" => %w[pdf], "gpus" => [ gpu.merge("memory" => 0) ], "services" => [] })

    Tenant.switch(@tenant) do
      assert_equal 8_589_934_592, fresh.about["gpus"].first["memory"]
      assert_equal "Run models on its NVIDIA GeForce GTX 1070, 8 GB.", fresh.plan.find { |line| line.key == "models" }.says
      assert fresh.plan.find { |line| line.key == "models" }.on
    end

    perform :hello, HELLO.merge("details" => { "readers" => %w[pdf], "gpus" => [ gpu.merge("model" => "Other", "memory" => 0) ], "services" => [] })

    Tenant.switch(@tenant) { assert_equal 0, fresh.about["gpus"].first["memory"] }
  end

  test "hello on a machine with a usable GPU and no model server wants the models and transcription parts, and each part's server is attached once it runs" do
    connected
    stream = LinkChannel.broadcasting_for(@machine)
    gpu = { "maker" => "NVIDIA", "model" => "NVIDIA GeForce GTX 1070", "memory" => 8_589_934_592, "driver" => "580.178.04" }

    perform :hello, HELLO.merge("details" => { "readers" => %w[pdf], "gpus" => [ gpu ], "services" => [] })

    assert_equal [ { "parts" => { "models" => { "port" => 11_440, "models" => %w[qwen3:8b gemma3:4b nomic-embed-text], "context" => 32_768, "keep_alive" => "30m" },
                                  "transcription" => { "port" => 11_441, "models" => %w[ggml-small-q8_0.bin] } } } ],
                 ActionCable.server.pubsub.broadcasts(stream).map { |held| JSON.parse(held) }
    Tenant.switch(@tenant) do
      assert_equal "Run models on its NVIDIA GeForce GTX 1070, 8 GB.", fresh.plan.find { |line| line.key == "models" }.says
      assert_empty Resource::OpenaiCompatible.where(via_id: @machine.id)
    end

    perform :health, HEALTH.merge("parts" => [ { "name" => "models", "version" => "0.40.6", "state" => "fetching", "pulls" => [] },
                                               { "name" => "transcription", "version" => "1.9.6", "state" => "fetching",
                                                 "pulls" => [ { "model" => "ggml-small-q8_0.bin", "done" => 1000, "total" => 264_464_607, "ready" => false } ] } ])
    Tenant.switch(@tenant) do
      assert_equal [ { "name" => "models", "version" => "0.40.6", "state" => "fetching", "pulls" => [] },
                     { "name" => "transcription", "version" => "1.9.6", "state" => "fetching",
                       "pulls" => [ { "model" => "ggml-small-q8_0.bin", "done" => 1000, "total" => 264_464_607, "ready" => false } ] } ], fresh.parts
      assert_empty Resource::OpenaiCompatible.where(via_id: @machine.id)
    end

    perform :health, HEALTH.merge("parts" => [ { "name" => "models", "version" => "0.40.6", "state" => "fetching", "pulls" => [] },
                                               { "name" => "transcription", "version" => "1.9.6", "state" => "running", "port" => 11_441,
                                                 "pulls" => [ { "model" => "ggml-small-q8_0.bin", "done" => 264_464_607, "total" => 264_464_607, "ready" => true } ] } ])
    Tenant.switch(@tenant) do
      listening = Resource::OpenaiCompatible.where(via_id: @machine.id).sole
      assert_equal [ "whisper-box", "Whisper on box", "http://127.0.0.1:11441/v1", "transcription" ],
                   [ listening.key, listening.name, listening.details["base_url"], listening.details["part"] ]
      assert_equal({ "transcription" => "ggml-small-q8_0.bin" }, listening.details["models"])
      assert_not listening.default_inference?, "a server that only transcribes is no default for chat"
      assert_equal listening, Resource.for_declared_role(:transcription)
    end

    perform :health, HEALTH.merge("parts" => [ { "name" => "models", "version" => "0.40.6", "state" => "running", "port" => 11_440,
                                                 "pulls" => [ { "model" => "qwen3:8b", "done" => 50, "total" => 100, "ready" => false }, { "model" => "x", "error" => "gone\u0007" } ] },
                                               { "name" => "shell", "state" => "running" } ])
    Tenant.switch(@tenant) do
      part = fresh.parts.sole
      assert_equal [ "running", 11_440 ], part.values_at("state", "port")
      assert_equal [ { "model" => "qwen3:8b", "done" => 50, "total" => 100, "ready" => false }, { "model" => "x", "done" => 0, "total" => 0, "ready" => false, "error" => "gone" } ], part["pulls"]

      attached = Resource::OpenaiCompatible.where(via_id: @machine.id).find_by!(key: "ollama-box")
      assert_equal [ "ollama-box", "Ollama on box", "http://127.0.0.1:11440/v1", "models" ], [ attached.key, attached.name, attached.details["base_url"], attached.details["part"] ]
      assert_equal({ "default" => "qwen3:8b", "vision" => "gemma3:4b", "embedding" => "nomic-embed-text" }, attached.details["models"])
      assert attached.default_inference?
      assert fresh.offers?("models"), "the part's server counts as a model server the machine lets xixo use"

      fresh.set_plan!("models", false)
      assert_not fresh.reload.offers?("models")
      assert_equal [ { "parts" => {} } ], ActionCable.server.pubsub.broadcasts(stream).last(1).map { |held| JSON.parse(held) }
    end
  end

  test "an upload is held for the machine to fetch and never goes out on the stream" do
    connected
    perform :hello, HELLO
    body = SecureRandom.random_bytes(Resource::Machine::MOST_CHUNKED + 10)
    stream = LinkChannel.broadcasting_for(@machine)
    ActionCable.server.pubsub.clear_messages(stream)

    staged = Tenant.switch(@tenant) { fresh.upload(StringIO.new(body)) }

    assert_equal body.bytesize, staged["size"]
    assert_empty ActionCable.server.pubsub.broadcasts(stream)

    Tenant.switch(@tenant) do
      exchange = LinkExchange.taken!(fresh, staged["upload"])
      sent = +""
      LinkExchange::Sending.new(exchange).each { |part| sent << part }

      assert_equal body, sent
      assert_equal 0, LinkChunk.count
      assert_nil LinkExchange.taken!(fresh, staged["upload"]), "an upload is served once"

      fresh.forget(staged["upload"])
      assert_equal 0, LinkExchange.count
    end
  end

  test "a machine cannot add chunks to an upload xixo staged" do
    connected
    perform :hello, HELLO

    staged = Tenant.switch(@tenant) { fresh.upload(StringIO.new("twelve bytes")) }
    perform :chunk, "request" => staged["upload"], "seq" => 1, "data" => Base64.strict_encode64("planted")

    Tenant.switch(@tenant) do
      assert_equal 0, LinkChunk.count
      assert_equal "twelve bytes", LinkExchange.find_by(request: staged["upload"]).blob.download
    end
  end

  test "a file's chunks are kept when they arrive after the reply, in any order" do
    connected
    perform :hello, HELLO
    thumbnail = SecureRandom.random_bytes(400)
    file_id = SecureRandom.uuid

    machine = asking(fresh) do |asked|
      perform :reply, "request" => asked["request"], "ok" => true, "result" => {
        "files" => [ { "role" => "thumbnail", "name" => "t.jpg", "size" => 400, "request_file" => file_id } ]
      }
      perform :chunk, "request" => file_id, "of" => asked["request"], "seq" => 1, "data" => Base64.strict_encode64(thumbnail[300..])
      perform :chunk, "request" => file_id, "of" => asked["request"], "seq" => 0, "data" => Base64.strict_encode64(thumbnail[0, 300])
    end

    kept = Tenant.switch(@tenant) do
      machine.exchanged("extract", {}) { |answer| answer.file(answer.files.first).then { |file| file.read.tap { file.close! } } }
    end

    assert_equal thumbnail, kept
  end

  test "a file named twice is one file" do
    connected
    perform :hello, HELLO

    Tenant.switch(@tenant) do
      parent = LinkExchange.create!(resource: @machine, request: SecureRandom.uuid, verb: "extract")
      file_id = SecureRandom.uuid

      first = LinkExchange.receiving(@machine, file_id, of: parent.request)
      again = LinkExchange.receiving(@machine, file_id, of: parent.request)

      assert_equal first, again
      assert_equal 1, parent.files.count
    end
  end

  test "a chunk numbered past what can be kept refuses the read" do
    connected
    perform :hello, HELLO

    exchange = Tenant.switch(@tenant) { LinkExchange.create!(resource: @machine, request: SecureRandom.uuid, verb: "read") }
    perform :chunk, "request" => exchange.request, "seq" => 2**31, "data" => Base64.strict_encode64("x")

    assert_equal "refused", Tenant.switch(@tenant) { exchange.reload.status }
  end

  test "a machine with too many questions open is not asked another" do
    connected
    perform :hello, HELLO

    Tenant.switch(@tenant) do
      LinkExchange::MOST_OPEN.times { LinkExchange.create!(resource: @machine, request: SecureRandom.uuid, verb: "list") }

      assert_raises(Resource::Failed) { fresh.ask("health") }
    end
  end

  test "hanging up after the machine is put away takes it offline" do
    connected
    perform :hello, HELLO

    Tenant.switch(@tenant) { fresh.update_columns(archived_at: Time.current) }
    unsubscribe

    Tenant.switch(@tenant) { assert_not fresh.connected? }
  end

  test "a client the machine was enrolled again past is shut out at its next message and at the next sweep" do
    connected
    perform :hello, HELLO
    closed = closing

    Tenant.switch(@tenant) { fresh.update_columns(details: fresh.details.merge("client_id" => "link-newer")) }
    perform :health, HEALTH

    assert_nil fresh.machine["health"]
    assert_equal [ { reason: "unknown_machine", reconnect: false } ], closed

    subscription.send(:expire)
    assert_equal [ { reason: "unknown_machine", reconnect: false } ] * 2, closed
  end

  test "a client the machine no longer names cannot subscribe" do
    stub_connection(tenant: @tenant, grant: nil, machine: @machine, client_id: "link-older")
    subscribe

    assert subscription.rejected?
  end

  test "the sweep lets the current client stay, and asks an expired one to sign in again" do
    connected
    closed = closing
    expired = false
    connection.define_singleton_method(:expired?) { expired }

    subscription.send(:expire)
    assert_empty closed

    expired = true
    subscription.send(:expire)
    assert_equal [ { reason: "unauthorized", reconnect: true } ], closed
  end

  test "an answer names files xixo link streamed back under their own ids" do
    connected
    perform :hello, HELLO
    thumbnail = SecureRandom.random_bytes(400)
    file_id = SecureRandom.uuid

    machine = asking(fresh) do |asked|
      perform :chunk, "request" => file_id, "of" => asked["request"], "seq" => 1, "data" => Base64.strict_encode64(thumbnail[300..])
      perform :chunk, "request" => file_id, "of" => asked["request"], "seq" => 0, "data" => Base64.strict_encode64(thumbnail[0, 300])
      perform :reply, "request" => asked["request"], "ok" => true, "result" => {
        "steps" => { "text" => { "result" => "hello" } },
        "files" => [ { "role" => "thumbnail", "name" => "t.webp", "size" => 400, "request_file" => file_id },
                     { "role" => "preview", "name" => "empty", "size" => 0, "request_file" => SecureRandom.uuid } ]
      }
    end

    kept = Tenant.switch(@tenant) do
      machine.exchanged("extract", { "source" => { "upload" => SecureRandom.uuid } }) do |answer|
        assert_equal "hello", answer.result.dig("steps", "text", "result")
        answer.files.map { |entry| answer.file(entry).then { |file| file.read.tap { file.close! } } }
      end
    end

    assert_equal [ thumbnail, "" ], kept
    assert_equal 0, Tenant.switch(@tenant) { LinkExchange.count + LinkChunk.count }
  end

  test "a file chunk needs an open question of this machine as its parent" do
    other = machine_on(@tenant, key: "other", connected: true)
    connected
    perform :hello, HELLO
    theirs = Tenant.switch(@tenant) { LinkExchange.create!(resource: other, request: SecureRandom.uuid, verb: "extract") }

    perform :chunk, "request" => SecureRandom.uuid, "seq" => 0, "data" => Base64.strict_encode64("x")
    perform :chunk, "request" => SecureRandom.uuid, "of" => SecureRandom.uuid, "seq" => 0, "data" => Base64.strict_encode64("x")
    perform :chunk, "request" => SecureRandom.uuid, "of" => theirs.request, "seq" => 0, "data" => Base64.strict_encode64("x")

    assert_equal 1, Tenant.switch(@tenant) { LinkExchange.count }
    assert_equal 0, Tenant.switch(@tenant) { LinkChunk.count }
  end

  private

    def connected
      stub_connection(tenant: @tenant, grant: nil, machine: @machine, client_id: @machine.client_id)
      subscribe
    end

    def closing
      closed = []
      connection.define_singleton_method(:close) { |**options| closed << options }
      connection.define_singleton_method(:expired?) { false } unless connection.respond_to?(:expired?)
      closed
    end

    def fresh
      Tenant.switch(@tenant) { Resource::Machine.find(@machine.id) }
    end

    def told(machine)
      ActionCable.server.pubsub.broadcasts(LinkChannel.broadcasting_for(machine)).map { |raw| JSON.parse(raw) }
    end

    def asking(machine)
      stream = LinkChannel.broadcasting_for(machine)
      answered = false

      machine.define_singleton_method(:waiting) do
        next if answered

        answered = true
        yield JSON.parse(ActionCable.server.pubsub.broadcasts(stream).last)
      end

      machine
    end
end
