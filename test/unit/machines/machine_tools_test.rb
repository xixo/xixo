require "test_helper"
require_relative "../../support/machines"

module ScriptedMachine
  class << self
    attr_accessor :script

    def staged = (@staged ||= [])

    def forgotten = (@forgotten ||= [])
  end

  def ask(verb, args = {}, within: nil)
    return super(verb, args, **{ within: within }.compact) if ScriptedMachine.script.nil?

    ScriptedMachine.script.call(verb.to_s, args.to_h.deep_stringify_keys)
  end

  def upload(io)
    return super if ScriptedMachine.script.nil?

    body = io.read.to_s.b
    ScriptedMachine.staged << body
    { "upload" => SecureRandom.uuid, "size" => body.bytesize }
  end

  def forget(request)
    return super if ScriptedMachine.script.nil?

    ScriptedMachine.forgotten << request
  end
end

Resource::Machine.prepend(ScriptedMachine)

class MachineToolsTest < ActiveSupport::TestCase
  include Machines

  setup do
    @tenant = Tenant.create!(subdomain: "tools-#{SecureRandom.hex(4)}", name: "Tools")
    @machine = machine_on(@tenant, folders: [ "/srv/media", "/srv/notes", "/srv/photos" ])
    @asked = []
    ScriptedMachine.script = lambda do |verb, args|
      @asked << [ verb, args ]
      @answers.fetch(verb) { raise "asked #{verb}" }.then { |held| held.respond_to?(:call) ? held.call(args) : held }
    end
    @answers = {}
  end

  teardown do
    ScriptedMachine.script = nil
    ScriptedMachine.staged.clear
    ScriptedMachine.forgotten.clear
    Current.reset
  end

  test "hello keeps the readers the machine describes that xixo knows, and whether it lends" do
    said = Resource::Machine::Hello.from("folders" => [ "/srv" ], "lend" => true,
                                         "details" => { "readers" => [ "pdf", "shell", 5, "text", "pdf" ], "gpus" => [ { "maker" => "NVIDIA", "model" => "GTX 1070", "memory" => 8_589_934_592, "driver" => "580.178.04" } ] })

    assert_equal %w[pdf text], said["extractors"]
    assert_equal %w[pdf text], said["details"]["readers"]
    assert_equal [ { "maker" => "NVIDIA", "model" => "GTX 1070", "memory" => 8_589_934_592, "driver" => "580.178.04" } ], said["details"]["gpus"]
    assert said["lend"]
    assert_equal [], Resource::Machine::Hello.from("details" => { "readers" => "pdf" })["extractors"]
    assert_not Resource::Machine::Hello.from("lend" => "yes")["lend"]
  end

  test "a machine whose plan runs no models refuses chat, and offers the rest" do
    offering(services: [ { "kind" => "ollama", "port" => 11_434 } ], off: [ "models" ])

    as_member do
      described = JSON.parse(text(called(key: "box", do: "describe")))

      assert_equal %w[health discover browse search read extract], described["commands"].keys

      reply = called(key: "box", do: "chat", input: { prompt: "hi" })
      assert reply.error?
      assert_match(/box does not offer chat: its plan runs no models. Turn models on for it on its card/, text(reply))

      assert_empty @asked
      assert_equal "error", AuditEvent.where(channel: "mcp").order(:id).last.status
    end
  end

  test "a machine offers write only with a writable folder, and chat only with a model server" do
    offering

    as_member do
      assert_equal %w[health discover browse search read extract], @machine.reload.commands.keys.map(&:to_s)

      offering(writable: [ "/srv/notes" ], services: [ { "kind" => "ollama", "port" => 11_434 } ])
      assert_equal %w[health discover browse search read write extract chat], @machine.reload.commands.keys.map(&:to_s)
    end
  end

  test "the plan's extract line decides whether the machine reads for others, and turning it off tells xixo link only which parts it wants" do
    offering(writable: [ "/srv/notes" ], services: [ { "kind" => "ollama", "port" => 11_434 } ], lend: true)

    as_member do
      @machine.reload
      assert_equal %w[health discover browse search read write extract chat], @machine.commands.keys.map(&:to_s)
      assert @machine.lends?
      assert_equal [ "/srv/notes" ], @machine.writable_folders
      assert_equal %w[catalog keep extract models internet], @machine.plan.map(&:key)
      assert @machine.plan.reject { |line| line.key.in?(%w[keep internet]) }.all?(&:on)
      assert_match(/online 0 of the last 10 days/, @machine.plan.find { |line| line.key == "keep" }.why)
      assert @machine.reads_for_others?

      told = []
      held = LinkChannel.method(:broadcast_to)
      LinkChannel.define_singleton_method(:broadcast_to) { |machine, message| told << [ machine.id, message ] }
      begin
        @machine.set_plan!("extract", false)
      ensure
        LinkChannel.define_singleton_method(:broadcast_to, held)
      end

      assert_equal [ [ @machine.id, { "parts" => {} } ] ], told
      assert_not @machine.reload.reads_for_others?
      assert_equal [ "extract" ], @machine.plan_off
      assert_raises(Resource::Refused) { @machine.set_plan!("shell", true) }
    end
  end

  test "a machine with no readers cannot extract, and the plan says why" do
    offering(readers: [])

    as_member do
      line = @machine.reload.plan.find { |held| held.key == "extract" }
      assert_not line.possible
      assert_not line.on
      assert_match(/None of the readers are installed on it/, line.why)
      assert_not @machine.reads_for_others?
    end
  end

  test "the machine's own config keeps lending off, and xixo says so" do
    offering(writable: [ "/srv/notes" ], lend: false)

    as_member do
      @machine.reload
      assert_equal %w[browse search read write extract], @machine.offered_tools
      assert_not @machine.lends?
      assert @machine.writes?
      assert_equal [ "/srv/notes" ], @machine.writable_folders
      assert_equal %w[lend], @machine.held_back
    end
  end

  test "a machine that shares no folder writable says how to share one" do
    offering

    as_member do
      error = assert_raises(ArgumentError) { @machine.reload.command("write", "folder" => "/srv/notes", "path" => "a.txt", "text" => "hi") }
      assert_match(/shares no folder writable. Run the link-up command on it again with a folder followed by :rw/, error.message)
    end
  end

  test "browse lists the shared folders, then the files of one, and refuses a folder the machine does not share" do
    offering(writable: [ "/srv/notes" ])
    @answers["browse"] = { "entries" => [ { "path" => "a.txt", "size" => 3, "modified_at" => "2026-10-12T10:00:00Z" } ], "cursor" => "a.txt" }

    as_member do
      folders = JSON.parse(text(called(key: "box", do: "browse")))["folders"]
      assert_equal [ { "folder" => "/srv/media", "writable" => false }, { "folder" => "/srv/notes", "writable" => true },
                     { "folder" => "/srv/photos", "writable" => false } ], folders

      listed = JSON.parse(text(called(key: "box", do: "browse", input: { folder: "/srv/media", limit: 5000 })))
      assert_equal [ "a.txt" ], listed["files"].map { |file| file["path"] }
      assert_equal "a.txt", listed["cursor"]
      assert_equal [ "browse", { "folder" => "/srv/media", "limit" => 200 } ], @asked.last

      refused = called(key: "box", do: "browse", input: { folder: "/etc" })
      assert refused.error?
      assert_match(/box shares no folder \/etc/, text(refused))
      assert_equal 1, @asked.size
    end
  end

  test "a folder attached for one person is out of reach of everyone else's token" do
    offering
    Tenant.switch(@tenant) do
      Resource::Filesystem.create!(key: "bobs", details: { "folder" => "/srv/photos" }, via: @machine, owner_subject: "bob")
    end

    as_member do
      folders = JSON.parse(text(called(key: "box", do: "browse")))["folders"].map { |held| held["folder"] }
      assert_equal %w[/srv/media /srv/notes], folders

      reply = called(key: "box", do: "read", input: { folder: "/srv/photos", path: "a.jpg" })
      assert reply.error?
      assert_match(/holds what is kept for one person/, text(reply))
      assert_empty @asked
    end
  end

  test "a shared folder that holds a file kept to one person is out of reach of everyone else's token" do
    offering
    Tenant.switch(@tenant) do
      storage = Resource::Filesystem.create!(key: "storage", details: { "folder" => "/srv/notes" }, via: @machine)
      kept = Feed.create!(type: Feed::FILE, key: "diary", title: "Diary")
      Reference.create!(feed: kept, resource: storage, locator_key: "diary.txt", locator: { "path" => "diary.txt" })
      kept.update_columns(readers: [ "bob" ])
    end
    @answers["browse"] = { "entries" => [] }

    as_member do
      assert_equal %w[/srv/media /srv/photos], JSON.parse(text(called(key: "box", do: "browse")))["folders"].map { |held| held["folder"] }
      assert_match(/holds what is kept for one person/, text(called(key: "box", do: "browse", input: { folder: "/srv/notes" })))
    end

    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.merge("operators" => %w[alice bob]))
      Current.grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "bob", "scope" => Grant::SIGN_IN.join(" ")))
      assert_not called(key: "box", do: "browse", input: { folder: "/srv/notes" }).error?
    end
  end

  test "read sends the head of a file from a machine that lends, and what xixo drew out from one that does not" do
    offering(lend: true)
    @answers["peek"] = { "data" => Base64.strict_encode64("# plans\nfirst"), "size" => 13, "total" => 900_000 }

    as_member do
      read = JSON.parse(text(called(key: "box", do: "read", input: { folder: "/srv/notes", path: "plans.md" })))
      assert_equal "# plans\nfirst", read["text"]
      assert read["truncated"]
      assert_equal [ "peek", { "folder" => "/srv/notes", "path" => "plans.md", "limit" => 256.kilobytes } ], @asked.last

      [ "../etc/passwd", "/etc/passwd", "a//b" ].each do |path|
        assert called(key: "box", do: "read", input: { folder: "/srv/notes", path: path }).error?, path
      end
    end

    offering(lend: false)
    Tenant.switch(@tenant) do
      folder = Resource::Filesystem.create!(key: "notes", details: { "folder" => "/srv/notes" }, via: @machine)
      feed = Feed.create!(type: Feed::FILE, key: "plans", title: "Plans")
      Analysis.create!(feed: feed, cause: "manual", status: "done", finished_at: Time.current,
                       steps: { "text" => { "result" => "the plans, as extracted", "finished_at" => Time.current.iso8601 } })
      Reference.create!(feed: feed, resource: folder, locator_key: "plans.md", locator: { "path" => "plans.md" })
    end

    as_member do
      @asked.clear
      read = JSON.parse(text(called(key: "box", do: "read", input: { folder: "/srv/notes", path: "plans.md" })))

      assert_equal "the plans, as extracted", read["text"]
      assert_match(/sets lend to false, so its files' bytes stay on it/, read["note"])
      assert_empty @asked
    end
  end

  test "write needs the command scope and a writable folder, and carries the bytes as an upload" do
    offering(writable: [ "/srv/notes" ])
    @answers["place"] = ->(args) { { "path" => args["path"], "size" => args["size"], "modified_at" => "2026-10-12T10:00:00Z" } }

    as_member(Grant::SIGN_IN - [ Tool::Resources::WRITES ]) do
      assert_not_includes Tool::Resources.for(Current.grant).input_schema.to_h.dig(:properties, :do, :enum), "write"

      reply = called(key: "box", do: "write", input: { folder: "/srv/notes", path: "x.md", text: "hi" })
      assert_match(/does not carry xixo:resources:command/, text(reply))
    end

    as_member do
      written = JSON.parse(text(called(key: "box", do: "write", input: { folder: "/srv/notes", path: "new/x.md", text: "hello" })))
      assert_equal 5, written["size"]
      verb, args = @asked.last
      assert_equal "place", verb
      assert_equal [ "/srv/notes", "new/x.md", false, 5 ], args.values_at("folder", "path", "replace", "size")
      assert LinkExchange.uuid?(args["upload"])
      assert_equal [ "hello" ], ScriptedMachine.staged
      assert_equal [ args["upload"] ], ScriptedMachine.forgotten

      read_only = called(key: "box", do: "write", input: { folder: "/srv/media", path: "x.md", text: "hi" })
      assert_match(/shares \/srv\/media read-only/, text(read_only))

      big = called(key: "box", do: "write", input: { folder: "/srv/notes", path: "x.bin", base64: Base64.strict_encode64("x" * (1.megabyte + 1)) })
      assert_match(/at most 1048576 bytes/, text(big))

      both = called(key: "box", do: "write", input: { folder: "/srv/notes", path: "x.md", text: "a", base64: "YQ==" })
      assert_match(/text or base64, and not both/, text(both))
      assert_equal 1, @asked.size
    end
  end

  test "extract runs the machine's extractors and answers with capped steps" do
    offering
    @answers["examine"] = { "extractor" => "pdf", "size" => 10, "sha256" => "ab",
                            "steps" => { "text" => { "result" => "y" * 100_000 }, "pages" => { "result" => { "count" => 3 } },
                                         "ocr" => { "error" => "tesseract is missing" } } }

    as_member do
      held = JSON.parse(text(called(key: "box", do: "extract", input: { folder: "/srv/media", path: "doc.pdf" })))

      assert_equal 64.kilobytes, held.dig("steps", "text", "result").size
      assert_equal 3, held.dig("steps", "pages", "result", "count")
      assert_equal "tesseract is missing", held.dig("steps", "ocr", "error")
      verb, args = @asked.last
      assert_equal "examine", verb
      assert_equal({ "folder" => "/srv/media", "path" => "doc.pdf" }, args["source"])
      assert_equal "application/pdf", args["mime"]
    end
  end

  test "chat asks the model server the machine found, and only one it found" do
    offering(services: [ { "kind" => "ollama", "port" => 11_434, "address" => nil } ])
    @answers["model"] = { "model" => "qwen3:8b", "text" => "four", "finish_reason" => "stop" }

    as_member do
      answered = JSON.parse(text(called(key: "box", do: "chat", input: { prompt: "two and two?", system: "Be brief." })))
      assert_equal({ "kind" => "ollama", "model" => "qwen3:8b", "text" => "four", "finish_reason" => "stop" }, answered)

      verb, args = @asked.last
      assert_equal "model", verb
      assert_equal({ "kind" => "ollama", "messages" => [ { "role" => "system", "content" => "Be brief." },
                                                         { "role" => "user", "content" => "two and two?" } ] }, args)

      other = called(key: "box", do: "chat", input: { prompt: "hi", kind: "lmstudio" })
      assert_match(/box runs ollama, and no lmstudio/, text(other))

      long = called(key: "box", do: "chat", input: { prompt: "x" * (64.kilobytes + 1) })
      assert_match(/at most 65536 bytes/, text(long))
      assert_equal 1, @asked.size
    end
  end

  test "chat asks the models part for its default model when no model is named" do
    offering(gpus: [ { "maker" => "NVIDIA", "model" => "GTX 1070", "memory" => 8_589_934_592, "driver" => "580.178.04" } ],
             parts: [ { "name" => "models", "state" => "running", "port" => 11_440 } ])
    @answers["model"] = { "model" => "qwen3:8b", "text" => "four", "finish_reason" => "stop" }

    as_member do
      called(key: "box", do: "chat", input: { prompt: "two and two?" })
      assert_equal "qwen3:8b", @asked.last.last["model"]

      called(key: "box", do: "chat", input: { prompt: "two and two?", model: "gemma3:4b" })
      assert_equal "gemma3:4b", @asked.last.last["model"]
    end
  end

  test "chat says the model is loading instead of waiting for it, so the client asks again" do
    offering(services: [ { "kind" => "ollama", "port" => 11_434, "address" => nil } ])
    @answers["model"] = { "kind" => "ollama", "model" => "qwen3:8b", "loading" => true, "loading_for" => 12 }

    as_member do
      reply = called(key: "box", do: "chat", input: { prompt: "two and two?" })
      assert reply.error?
      assert_equal "qwen3:8b is loading on box and has been for 12 seconds. Loading takes about half a minute. Ask again then", text(reply)

      @answers["model"] = { "kind" => "ollama", "model" => "qwen3:8b", "loading" => true }
      assert_equal "qwen3:8b is loading on box. Loading takes about half a minute. Ask again then",
                   text(called(key: "box", do: "chat", input: { prompt: "two and two?" }))

      @answers["model"] = { "kind" => "ollama", "model" => "qwen3:8b", "text" => "four", "finish_reason" => "stop" }
      assert_equal "four", JSON.parse(text(called(key: "box", do: "chat", input: { prompt: "two and two?" })))["text"]
    end
  end

  test "a machine's readers count once it has read xixo's small file, and a failed read says so on the plan" do
    offering(lend: true)
    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge("version" => "0.9.0", "proof" => nil)))
      @machine.reload

      assert_not @machine.proven?
      assert_not @machine.extracts?("pdf")
      assert_not @machine.reads_for_others?
      assert_match(/xixo checks that it reads a small file first/, @machine.plan.find { |line| line.key == "extract" }.why)

      @answers["extract"] = { "extractor" => "text", "steps" => { "text" => { "result" => Resource::Machine::Proof::SENTENCE } } }
      Resource::Machine::Proof.prove!(@machine)

      verb, args = @asked.last
      assert_equal "extract", verb
      assert_equal [ "text/plain", "xixo-proof.txt", Resource::Machine::Proof::SENTENCE.bytesize ], args.values_at("mime", "filename", "size")
      assert_equal [ Resource::Machine::Proof::SENTENCE ], ScriptedMachine.staged
      assert_equal 1, ScriptedMachine.forgotten.size
      assert @machine.proven?
      assert @machine.extracts?("pdf")
      assert @machine.reads_for_others?
      assert_equal [ %w[pdf text], "0.9.0", true ], @machine.proof.values_at("readers", "version", "ok")
      assert_match(/It read xixo's small file with the xixo link it runs now\./, @machine.plan.find { |line| line.key == "extract" }.why)

      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge("version" => "0.9.1")))
      assert_not @machine.reload.proven?

      @answers["extract"] = { "extractor" => "text", "steps" => { "text" => { "result" => "garbled" } } }
      Resource::Machine::Proof.prove!(@machine)
      assert_not @machine.proven?
      assert_match(/It failed to read xixo's small file: box read the file as "garbled" Nothing is sent/, @machine.plan.find { |line| line.key == "extract" }.why)

      @answers["extract"] = ->(_) { raise Resource::Failed, "box: xixo link did not answer extract in 2 minutes" }
      Resource::Machine::Proof.prove!(@machine)
      assert_equal "box: xixo link did not answer extract in 2 minutes", @machine.proof["error"]
    end
  end

  test "search answers from xixo's index of the machine's folders and from a walk of their names" do
    offering
    feed = nil
    Tenant.switch(@tenant) do
      folder = Resource::Filesystem.create!(key: "notes", details: { "folder" => "/srv/notes" }, via: @machine)
      feed = Feed.create!(type: Feed::FILE, key: "plans", title: "Plans")
      Reference.create!(feed: feed, resource: folder, locator_key: "plans.md", locator: { "path" => "plans.md" })
      @elsewhere = Feed.create!(type: Feed::NOTE, key: "elsewhere", title: "Plans elsewhere")
    end
    @answers["find"] = { "matches" => [ { "folder" => "/srv/media", "path" => "plans.mp4", "size" => 9 },
                                        { "folder" => "/etc", "path" => "plans" } ], "visited" => 20_000, "complete" => false }

    as_member do
      original = SearchIndex.method(:search)
      found = [ @elsewhere.id, feed.id ]
      SearchIndex.define_singleton_method(:search) { |*, **| found }

      begin
        held = JSON.parse(text(called(key: "box", do: "search", input: { query: "plans" })))

        assert_equal [ [ "/srv/notes", "plans.md" ] ], held["indexed"].map { |found| found.values_at("folder", "path") }
        assert_equal [ [ "/srv/media", "plans.mp4" ] ], held["named"].map { |found| found.values_at("folder", "path") }
        assert_match(/stopped before it reached every file/, held["note"])
        assert_equal [ "find", { "query" => "plans", "limit" => 100 } ], @asked.last
      ensure
        SearchIndex.define_singleton_method(:search, original)
      end
    end
  end

  test "someone the machine does not list among its operators reaches only what xixo drew out" do
    offering(writable: [ "/srv/notes" ], services: [ { "kind" => "ollama", "port" => 11_434 } ], lend: true)
    @answers["find"] = { "matches" => [ { "folder" => "/srv/media", "path" => "plans.mp4" } ], "complete" => true }

    as_member(subject: "carol") do
      assert_equal %w[health discover search read], @machine.reload.commands.keys.map(&:to_s)

      { "browse" => {}, "extract" => { folder: "/srv/media", path: "a.pdf" },
        "write" => { folder: "/srv/notes", path: "x.md", text: "hi" }, "chat" => { prompt: "hi" } }.each do |verb, input|
        reply = called(key: "box", do: verb, input: input)

        assert reply.error?, verb
        assert_match(/box lets only its operators/, text(reply))
      end

      read = JSON.parse(text(called(key: "box", do: "read", input: { folder: "/srv/notes", path: "plans.md" })))
      assert_nil read["text"]
      assert_match(/does not list among its operators/, read["note"])

      searched = JSON.parse(text(called(key: "box", do: "search", input: { query: "plans" })))
      assert_empty searched["named"]
      assert_match(/does not list among its operators/, searched["note"])
      assert_empty @asked
    end

    as_member(Grant::SCOPES, subject: "carol") do
      @answers["browse"] = { "entries" => [] }
      assert_not called(key: "box", do: "browse", input: { folder: "/srv/media" }).error?
    end
  end

  test "an administrator who attaches a machine operates it, and anyone else does not" do
    Tenant.switch(@tenant) do
      Current.grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "dana", "scope" => Grant::SCOPES.join(" ")))
      attached = Resource::Machine.create!(key: "studio", details: { "folders" => [] })
      assert_equal [ "dana" ], attached.operators

      Current.grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "erin", "scope" => Grant::SIGN_IN.join(" ")))
      assert_empty Resource::Machine.create!(key: "other", details: { "folders" => [] }).operators
    end
  end

  test "the server's own machine is operated by the first administrator xixo sees after it appears" do
    Tenant.switch(@tenant) do
      local = Resource::Machine.local!
      assert_empty local.operators

      Resource::Machine.adopted_by!(Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "erin", "scope" => Grant::SIGN_IN.join(" "))))
      Resource::Machine.adopted_by!(Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "dana", "scope" => Grant::SCOPES.join(" "))))
      Resource::Machine.adopted_by!(Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => "fay", "scope" => Grant::SCOPES.join(" "))))

      assert_equal [ "dana" ], local.reload.operators
    end
  end

  test "one long call waits on a machine at a time, for each person and for each machine" do
    offering(services: [ { "kind" => "ollama", "port" => 11_434 } ])
    nested = nil
    @answers["model"] = { "model" => "m", "text" => "ok" }
    @answers["examine"] = lambda do |_args|
      nested = called(key: "box", do: "chat", input: { prompt: "hi" })
      { "extractor" => "pdf", "steps" => {} }
    end

    as_member do
      assert_not called(key: "box", do: "extract", input: { folder: "/srv/media", path: "a.pdf" }).error?
      assert nested.error?
      assert_match(/busy with another long call|already waiting on an answer for you/, text(nested))

      assert_not called(key: "box", do: "chat", input: { prompt: "hi" }).error?
    end
  end

  private

    def offering(writable: [], services: [], lend: false, readers: %w[pdf text], off: [], gpus: [], parts: [])
      Tenant.switch(@tenant) do
        @machine.reload.update!(details: @machine.details.merge(
          "plan" => off.index_with(false),
          "machine" => @machine.machine.merge(
            "writable" => writable, "services" => services, "lend" => lend, "extractors" => readers, "parts" => parts,
            "proof" => { "ok" => true, "readers" => readers },
            "details" => { "readers" => readers, "services" => services, "gpus" => gpus }
          )
        ))
      end
    end

    def as_member(scopes = Grant::SIGN_IN, subject: "alice")
      Tenant.switch(@tenant) do
        Current.grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new("sub" => subject, "scope" => scopes.join(" ")))
        yield
      end
    end

    def called(**arguments)
      Tool::Resources.call(server_context: {}, **arguments)
    end

    def text(reply)
      reply.content.first[:text]
    end
end
