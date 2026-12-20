class AskChannel < ApplicationCable::Channel
  MOST_TYPED = 64.kilobytes
  MOST_SAID = 64.kilobytes
  MOST_ERROR = 300
  MOST_ASKED = 2000
  EVENTS = %w[data moved ended refused].freeze
  UUID = LinkExchange::UUID

  module Sealed
    module_function

    def encode(message)
      box.encrypt_and_sign(message)
    end

    def decode(message)
      box.decrypt_and_verify(message)
    end

    def box
      @box ||= ActiveSupport::MessageEncryptor.new(
        Rails.application.key_generator.generate_key("ask", ActiveSupport::MessageEncryptor.key_len("aes-256-gcm")),
        cipher: "aes-256-gcm", serializer: JSON
      )
    end
  end

  class << self
    def heard(machine, id)
      "ask:#{machine.tenant_id}:#{machine.id}:#{id}"
    end

    def asked(machine)
      "ask:#{machine.tenant_id}:#{machine.id}"
    end

    def ask(machine, message)
      ActionCable.server.broadcast(asked(machine), { "ask" => message }, coder: Sealed)
    end

    def kept(machine, id, feed)
      return unless id.is_a?(String) && id.match?(UUID)

      ActionCable.server.broadcast(heard(machine, id), { "event" => "kept", "feed" => feed.id.to_s }, coder: Sealed)
    end

    def told(machine, said)
      id, event = said.values_at("id", "event")
      return unless id.is_a?(String) && id.match?(UUID) && EVENTS.include?(event)

      data = said["data"]
      return if data && !(data.is_a?(String) && data.bytesize <= MOST_SAID)

      ActionCable.server.broadcast(
        heard(machine, id),
        { "event" => event, "seq" => said["seq"].to_i, "data" => data,
          "error" => Resource::Machine::Hello.text(said["error"])&.first(MOST_ERROR) }.compact,
        coder: Sealed
      )
    end
  end

  periodically :lapse, every: 15.seconds

  def subscribed
    held = admitted(params["ticket"])
    return reject if held.nil?

    @machine = held.machine
    @program = held.program
    @folder = held.folder
    @id = SecureRandom.uuid
    stream_from self.class.heard(@machine, @id), coder: Sealed
  end

  def open(data)
    return if @machine.nil? || @opened

    @opened = true
    Tenant.switch(tenant) do
      AuditEvent.record(channel: "cable", action: "ask_with", status: "ok", grant: grant,
                        told: "opened #{@program} on #{@machine.key}#{" in dev mode in #{@folder}" if @folder}",
                        arguments: { "key" => @machine.key, "program" => @program, "folder" => @folder }.compact)
    end
    ask("open", "tool" => @program, **{ "folder" => @folder }.compact, **sized(data), **question(data), **session(data))
  end

  def type(data)
    typed, seq = data.values_at("data", "seq")
    return unless typed.is_a?(String) && typed.bytesize <= MOST_TYPED && seq.is_a?(Integer)

    ask("type", "data" => typed, "seq" => seq)
  end

  def size(data)
    ask("size", **sized(data))
  end

  def taken(data)
    ask("taken", "taken" => data["taken"]) if data["taken"].is_a?(Integer)
  end

  def finish
    ask("end")
  end

  def renew(data)
    return if @machine.nil?

    held = admitted(data["ticket"])
    lapsed unless held&.machine == @machine && held&.program == @program && held&.folder == @folder
  end

  def unsubscribed
    ask("leave")
  end

  private

    def admitted(ticket)
      return nil if grant.nil? || grant.agent?

      Tenant.switch(tenant) { Resource::Machine.admitted(ticket, tenant: tenant, grant: grant) }
              &.tap { @until = Resource::Machine::Asks::TICKET_LASTS.from_now }
    end

    def ask(act, **rest)
      return unless @machine && @opened

      self.class.ask(@machine, { "id" => @id, "do" => act, **rest })
    end

    def question(data)
      said = data["question"]

      said.is_a?(String) && said.present? ? { "question" => said.first(MOST_ASKED) } : {}
    end

    def session(data)
      id = data["session"]

      id.is_a?(String) && id.match?(AskSession::UUID) ? { "session" => id } : {}
    end

    def sized(data)
      { "cols" => data["cols"].to_i.clamp(20, 500), "rows" => data["rows"].to_i.clamp(5, 300) }
    end

    def lapse
      lapsed if @machine && @until.past?
    end

    def lapsed
      ask("leave")
      @machine = nil
      stop_all_streams
      transmit({ "event" => "lapsed" })
    end
end
