class Resource
  class Machine < Resource
    class Refusal < Resource::Failed; end
    class NotStarted < Resource::Unreachable; end

    MOST_CHUNKED = 256.kilobytes
    QUIET_AFTER = 3.minutes
    CARRIED_KEPT = 30
    ANSWERED_WITHIN = 30.seconds
    KEYFRAMES_WITHIN = 90.seconds
    ASKED_AGAIN_AFTER = 10.seconds
    READ_STALLS_AFTER = 60.seconds
    POLLED_EVERY = 0.05
    MOST_POLLED_EVERY = 0.5
    MOST_FOLDERS = 64
    MOST_SERVICES = 16
    MOST_DISKS = 32
    MOST_TEXT = 255
    MOST_WARNINGS = 16
    MOST_WARNING = 500
    MOST_PATH = 4096
    MOST_RESULT = 4.megabytes
    SERVICE_KINDS = %w[ollama lmstudio].freeze
    PUT_AWAY_TRIES = 3
    EXTRACTORS = %w[pdf image media doc epub xlsx calendar pkpass email contact data text fallback].freeze
    READ_AS = {
      "pdf" => "PDFs", "image" => "photos", "media" => "audio and video", "doc" => "office documents",
      "epub" => "books", "xlsx" => "spreadsheets", "calendar" => "calendars", "pkpass" => "passes", "email" => "email",
      "contact" => "contacts", "data" => "data files", "text" => "text", "fallback" => "files of unknown kinds"
    }.freeze
    LOCAL = "local".freeze
    SERVER = "xixo server".freeze
    MINTED = "minted_at".freeze
    CLIENT_ID = /\A[A-Za-z0-9._:-]{1,200}\z/

    include Tools
    include Updates
    include SharedFolders
    include Repositories
    include Pages
    include Asks

    serves :transport

    before_validation(on: :create) { operated_by!(Current.grant) }

    validate :shared_by_everyone
    validate :operators_chosen_by_its_owner, if: -> { persisted? && own? && will_save_change_to_details? }

    after_commit :hang_up, on: %i[update destroy], if: -> { put_away_now? || client_replaced? }

    class << self
      def attaching
        {
          label: "A machine running xixo link",
          blurb: "A machine links itself up with one command from the Resources page, and an administrator " \
                 "approves it.",
          names: "A name for the machine",
          fields: [
            field("operators", "Who operates it", kind: "lines",
                  help: "The masks subjects, one per line, whose clients may use the machine's tools: browse its " \
                        "folders, read its files' bytes, write into them, run its readers, and ask its model " \
                        "server. The administrator who approves the machine is listed on their own. Anyone else " \
                        "reaches a file on it only as an item, in a folder attached in xixo that they may see.")
          ]
        }
      end

      def approved!(request, client_id)
        create!(
          key: free_key(request.hostname), name: short(request.hostname).presence || request.hostname,
          details: {
            "client_id" => client_id,
            "operators" => [ request.decided_by ].compact,
            "approved" => { "by" => request.decided_by, "at" => request.decided_at&.utc&.iso8601, "own" => request.own? || nil }.compact,
            "about" => request.details.to_h.except("off", "own").merge("folders" => request.folders, "writable" => request.writable),
            "plan" => request.off.index_with(false)
          }
        )
      end

      def short(name)
        name.to_s.downcase.split(".").first
      end

      def base_key(hostname)
        hostname.to_s.split(".").first.to_s.gsub(/[^a-z0-9-]+/, "-").delete_prefix("-").delete_suffix("-").presence || "machine"
      end

      def free_key(hostname)
        base = base_key(hostname)
        taken = where("resources.key = ? OR resources.key LIKE ?", base, "#{sanitize_sql_like(base)}-%").pluck(:key)

        ([ base ] + (2..).lazy.map { |n| "#{base}-#{n}" }.first(taken.size + 1)).find do |key|
          key != LOCAL && !taken.include?(key)
        end
      end

      def command_schema
        { health: {}, discover: {} }.merge(tools_schema)
      end

      def command_help
        tools_help
      end

      def routable?
        true
      end

      def enrolled(client_id)
        return nil if client_id.blank?

        active.find_by("resources.details ->> 'client_id' = ?", client_id.to_s)
      end

      def carried_for!(resource, grant)
        return unless resource.via.is_a?(Machine)

        resource.via.kept_from!(grant)
        return if grant&.administers?

        raise Resource::Refused, "only an administrator reaches a folder through a machine running xixo link. " \
                                 "#{Grant::ADMINISTERING}"
      end

      def local
        active.find_by("resources.details ->> 'local' = 'true'")
      end

      def pool
        active.order(:id).select { |machine| machine.connected? && machine.reads_for_others? }
      end

      def carried!(bytes, *machines)
        machines.select { |held| held.is_a?(Resource::Machine) }.uniq(&:id).each { |machine| machine.carried!(bytes) }
      end

      def holding(resources)
        machines = active.to_a
        by_id = machines.index_by(&:id)
        local = machines.find(&:local?)

        resources.to_h do |resource|
          next [ resource.id, nil ] if resource.is_a?(Machine)

          [ resource.id, by_id[resource.via_id] || local ]
        end
      end

      def local!
        held = find_by(key: LOCAL) || create!(key: LOCAL, name: SERVER, details: { "local" => true })
        held.update!(name: SERVER) if held.name == "Hub"
        held
      end

      def adopted_by!(grant)
        return unless grant&.administers? && grant.speaks_for.present?

        adopted = where(key: LOCAL).where("NOT (resources.details ? 'operators')").update_all(
          [ "details = details || jsonb_build_object('operators', jsonb_build_array(?::text))", grant.speaks_for ]
        )
        local&.catalog_shared! if adopted.positive?
      end

      def binaries
        Pathname.new(ENV.fetch("XIXO_LINK_DIR", "/opt/xixo-link"))
      end
    end

    def machine
      details.to_h["machine"].to_h
    end

    def client_id
      details.to_h["client_id"]
    end

    def offered_folders
      Array(machine["folders"])
    end

    def writable_folders
      Array(machine["writable"]) & offered_folders
    end

    def kept_folders
      Array(machine["kept"]) & offered_folders
    end

    def spaces
      Filesystem.active.where(via_id: id).where("resources.details ->> 'space' = 'true'")
                .pluck(Arel.sql("resources.details ->> 'folder'")) & writable_folders
    end

    def heard_from?
      machine.key?("folders")
    end

    def extractors
      Array(machine["extractors"])
    end

    def warnings
      Array(machine["warnings"]).grep(String)
    end

    def extracts?(kind)
      proven? && extractors.include?(kind.to_s)
    end

    def proof
      machine["proof"].to_h
    end

    def proven?
      proof["ok"] == true && Proof.current?(self)
    end

    def proof_state
      return :passed if proven?
      return :proven if extractors.empty?
      return proof["error"].to_s if proof["ok"] == false && Proof.current?(self)

      :checking
    end

    def proved!(result)
      merge_machine!("proof" => result)
      reload
      ResumeParkedJob.perform_later(id) if result["ok"] && Analysis.parked.exists?
      announce!
    end

    def local?
      details.to_h["local"] == true
    end

    def about
      said = machine["details"].to_h
      approved = details["about"].to_h
      return approved if said.blank?
      return said unless said.key?("gpus")

      said.merge("gpus" => Description.remembered(said["gpus"], approved["gpus"]))
    end

    def plan
      Plan.lines(planned_about, folders: planned_folders, writable: planned_writable, off: plan_off,
                 online: online_days, local: local?, proof: proof_state, internet: internet_state)
    end

    def online_days
      Uptime.online_days(machine["seen_days"])
    end

    def carried(days = CARRIED_KEPT)
      first = Uptime.today - (days - 1)

      machine["carried"].to_h.sum do |day, bytes|
        on = Uptime.date(day)
        on && on >= first ? bytes.to_i : 0
      end
    end

    def carried!(bytes)
      return if bytes.to_i <= 0

      day = Uptime.today.iso8601
      Resource.where(id: id).update_all([ <<~SQL.squish, day, day, bytes.to_i ])
        details = jsonb_set(details, '{machine}', COALESCE(details -> 'machine', '{}'::jsonb) || jsonb_build_object('carried',
          COALESCE(details -> 'machine' -> 'carried', '{}'::jsonb) ||
          jsonb_build_object(?::text, COALESCE((details -> 'machine' -> 'carried' ->> ?)::bigint, 0) + ?::bigint)))
      SQL
    end

    def trim_carried!
      held = machine["carried"].to_h
      return if held.size <= CARRIED_KEPT

      merge_machine!("carried" => held.sort.last(CARRIED_KEPT).to_h)
    end

    def keeps?
      plans?("keep")
    end

    def plans?(key)
      plan.find { |line| line.key == key.to_s }&.on == true
    end

    def plan_off
      details.to_h["plan"].to_h.select { |_, on| on == false }.keys & Plan::KEYS
    end

    def set_plan!(key, on)
      raise Resource::Refused, "the plan has no line #{key}" unless Plan::KEYS.include?(key.to_s)

      update!(details: details.to_h.merge("plan" => details.to_h["plan"].to_h.merge(key.to_s => on == true)))
      catalog_shared!
      restate_folders!
      ProveMachineJob.perform_later(id) if key.to_s == "extract" && on && connected? && Proof.due?(self)
      tell_parts! if connected?
      attach_found!
      ResumeParkedJob.perform_later(id) if on && Analysis.parked.exists?
      announce!
    end

    def attach_found!
      return unless plans?("models") && archived_at.nil?

      held = OpenaiCompatible.where(via_id: id).to_a
      (Array(machine["services"]) + served_parts).each do |service|
        next if held.any? { |server| server.base_url.to_s.include?(":#{service['port']}/") }

        served = Plan::SERVED_AS.fetch(service["kind"], service["kind"])
        made = OpenaiCompatible.new(
          key: found_key(service), name: local? ? served : "#{served} on #{name.presence || key}", via: self,
          details: { "base_url" => OpenaiCompatible.address_on("127.0.0.1", port: service["port"]),
                     "models" => service["models"], "part" => service["part"] }.compact
        )
        next Rails.logger.warn("#{key} could not attach #{made.key}: #{made.errors.full_messages.to_sentence}") unless made.save

        made.make_default_inference! if chats?(made) && Resource.capable_of(:inference).where.not(id: made.id).none? { |held| chats?(held) }
      end
    end

    def chats?(server)
      !server.is_a?(OpenaiCompatible) || server.models.except(OpenaiCompatible::TRANSCRIPTION_ROLE, OpenaiCompatible::EMBEDDING_ROLE).any? ||
        server.models.empty?
    end

    def lends?
      machine["lend"] == true
    end

    def writes?
      offers?("write")
    end

    def held_back
      heard_from? && machine["lend"] == false ? [ "lend" ] : []
    end

    def seen_at
      Time.iso8601(machine["seen_at"].to_s)
    rescue ArgumentError
      nil
    end

    def connected?
      live?(machine) || (persisted? && live?(Resource.where(id: id).pick(:details).to_h["machine"].to_h))
    end

    def reads_for_others?
      plans?("extract") && proven?
    end

    def announce!
      XixoSchema.subscriptions.trigger(:machine_changed, { id: id.to_s }, Resource.find(id), scope: tenant_id)
      XixoSchema.subscriptions.trigger(:machine_changed, {}, Resource.find(id), scope: tenant_id)
    rescue StandardError => e
      Rails.logger.warn "machine #{id} could not announce: #{e.message}"
      Rails.error.report(e, handled: true)
    end

    def check!
      reload unless new_record? || changed?
      return true if connected?
      raise Resource::Failed, "#{key}: xixo link beside the server has not enrolled yet" if client_id.blank? && local?
      raise Resource::Failed, "#{key}: the machine is not linked. Run the link-up command on it again" if client_id.blank?
      raise Resource::Failed, "#{key}: xixo link has never connected" if seen_at.nil?

      raise Resource::Failed, "#{key}: xixo link was last heard from #{seen_at.utc.iso8601}"
    end

    def carries?(resource)
      resource.is_a?(Filesystem) || resource.is_a?(OpenaiCompatible) || (resource.is_a?(Repository) && hosts_git?)
    end

    def git(repository_id, args, input: nil, within: ANSWERED_WITHIN)
      staged = input.nil? ? {} : upload(input)

      exchanged("git", args.merge(staged).merge("repository" => repository_id.to_s), within: within) do |answer|
        Reading.new(self, answer.exchange, size: answer.result.to_h["size"]).file
      end
    ensure
      forget(staged["upload"]) if staged.present?
    end

    def reach!(_target)
      raise Resource::Refused, "#{key} reaches only the folders it shares"
    end

    def covers
      []
    end

    def offline_peer(_host)
      return nil if connected?

      { "host_name" => machine["hostname"].presence || key, "last_seen" => seen_at&.utc&.iso8601 }
    end

    def discovered(services: false)
      offered_folders.map do |path|
        {
          "host_name" => File.basename(path).downcase.gsub(/[^a-z0-9]+/, "-").delete_prefix("-").delete_suffix("-").presence,
          "dns_name" => machine["hostname"],
          "addresses" => [],
          "online" => connected?,
          "last_seen" => seen_at&.utc&.iso8601,
          "services" => [ { "name" => "folder", "port" => 0, "type" => Filesystem.sti_name, "address" => path } ]
        }
      end
    end

    def command_health
      ask("health")
    end

    def command_discover
      held = Filesystem.visible_to(Current.grant).where(via_id: id).to_h { |folder| [ folder.folder, folder.key ] }
      nodes = discovered.map do |node|
        node.merge("resource" => held[node["services"].first["address"]]).compact
      end

      { "transport" => key, "nodes" => nodes }
    end

    def ask(verb, args = {}, within: ANSWERED_WITHIN)
      exchanged(verb, args, within: within, &:result)
    end

    def exchanged(verb, args = {}, within: ANSWERED_WITHIN, started_within: nil)
      exchange = asked(verb, args, within: within)
      result = awaited(exchange, verb, within, (started_within if announces_starts?)) { tell(exchange, verb, args, within) }
      settled = true

      yield Answer.new(self, exchange, result)
    rescue Refusal
      settled = true
      raise
    ensure
      if exchange
        LinkExchange.apart { LinkExchange.where(id: exchange.id).delete_all }
        abandon(exchange) unless settled
      end
    end

    def asking(verb, args = {})
      asked(verb, args)
    end

    def abandon(exchange)
      LinkChannel.broadcast_to(self, { "cancel" => exchange.request })
    rescue StandardError => e
      Rails.logger.warn("#{key}: xixo could not tell xixo link to stop #{exchange.verb}: #{e.message}")
    end

    def relayed_upload(size)
      raise Resource::Offline, "#{key}: xixo link is not connected" unless connected?

      LinkExchange.apart do
        raise Resource::Failed, "#{key}: xixo link already has #{LinkExchange::MOST_OPEN} questions open" if LinkExchange.crowded?(self)

        LinkExchange.create!(resource_id: id, request: SecureRandom.uuid, verb: LinkExchange::UPLOAD, expected: size)
      end
    end

    def read(folder, path, within: ANSWERED_WITHIN)
      exchanged("read", { "folder" => folder, "path" => path }, within: within) do |answer|
        Reading.new(self, answer.exchange, size: answer.result.to_h["size"]).file
      end
    end

    def stream(folder, path, offset: 0, length: nil)
      args = { "folder" => folder, "path" => path }
      args = args.merge("offset" => offset.to_i, "length" => length.to_i) if offset.to_i.positive? || length
      streamed("read", args)
    end

    def cuts?
      machine["cuts"] == true
    end

    def converts?
      machine["converts"] == true
    end

    def sizes?
      machine["sizes"] == true
    end

    def moments?
      machine["moments"] == true
    end

    def keyframes(folder, path)
      ask("keyframes", { "folder" => folder, "path" => path }, within: KEYFRAMES_WITHIN).to_h
    end

    def cut(folder, path, from:, to:, audio:, track: 0, video: Segments::COPY, height: nil)
      args = { "folder" => folder, "path" => path, "from" => from.to_f, "to" => to.to_f, "audio" => audio, "track" => track.to_i }
      args["video"] = video unless video == Segments::COPY
      args["height"] = height.to_i if height

      streamed("cut", args)
    end

    def glimpse(folder, path, limit:, within: ANSWERED_WITHIN)
      exchanged("read", { "folder" => folder, "path" => path, "limit" => limit }, within: within) do |answer|
        held = answer.result.to_h
        file = Reading.new(self, answer.exchange, size: held["size"]).file

        begin
          [ file.read(limit).to_s, held["total"].is_a?(Integer) ? held["total"] : held["size"] ]
        ensure
          file.close!
        end
      end
    end

    def upload(io)
      raise Resource::Offline, "#{key}: xixo link is not connected" unless connected?

      LinkExchange.apart { held(io) }
    end

    def forget(request)
      LinkExchange.apart { LinkExchange.where(resource_id: id, request: request.to_s).destroy_all }
    end

    def waiting
      sleep(@pause || POLLED_EVERY)
    end

    def announces_starts?
      machine["starts"] == true
    end

    def asked_again_after
      ASKED_AGAIN_AFTER
    end

    def greeted!(said, session:)
      merge_machine!(Hello.from(said).merge("session" => session, "connected" => true, "seen_at" => now_stamp, "seen_days" => seen_days))
      update_columns(offline_host: nil, offline_last_seen_at: nil, checked_at: Time.current, check_error: nil)
      reload
      noted_update!
      offer_update!
      tell_parts!
      restate_folders!
      catalog_shared!
      attach_found!
      recheck_carried!
      RemoveRepositoriesJob.perform_later(id) if owed_removals.any?
      ProveMachineJob.perform_later(id) if Proof.due?(self)
      ResumeParkedJob.perform_later(id) if Analysis.parked.exists?
      announce!
    end

    def recheck_carried!
      away = Resource.active.where(via_id: id).where.not(offline_host: nil)
      ids = away.pluck(:id)
      away.update_all(checked_at: nil)
      ids.each { |held| CheckResourceJob.perform_later(held) }
    end

    def restate_folders!
      Filesystem.where(via_id: id).find_each do |folder|
        held = folder.served
        folder.update_columns(serving: held) unless folder.serving == held
      end
    end

    def changed!(said)
      said = said.to_h
      folder = Hello.folder(said["folder"])
      return if folder.nil? || !offered_folders.include?(folder)

      paths = Hello.listed(said["paths"]).first(Filesystem::MOST_CHANGED).select { |path| Filesystem.inside?(path) }.uniq
      Filesystem.active.where(via_id: id).where.not(walked_at: nil)
                .where("resources.details ->> 'folder' = ?", folder).find_each do |held|
        held.changed_later!(paths, everything: said["overflow"] == true)
      end
    end

    def heard!(said)
      health = Health.from(said)
      merge_machine!("health" => health, "parts" => health["parts"], "warnings" => Hello.warnings(said.to_h["warnings"]),
                     "seen_at" => now_stamp, "seen_days" => seen_days)
      update_columns(checked_at: Time.current, check_error: nil) if check_error.present?
      reload
      trim_carried!
      restate_folders!
      attach_found!
    end

    def parts
      Array(machine["parts"]).select { |held| held.is_a?(Hash) }
    end

    def wanted_parts
      return {} unless plans?("models") && Plan.installs_models?(planned_about)

      Parts.wanted_for(Parts.gpu_for_models(planned_about))
    end

    def tell_parts!
      LinkChannel.broadcast_to(self, { "parts" => wanted_parts })
    end

    def parted!(session:)
      Resource.where(id: id)
              .where("resources.details -> 'machine' ->> 'session' = ?", session.to_s)
              .update_all([ <<~SQL.squish, now_stamp, machine["hostname"].presence || key, Time.current ])
                details = jsonb_set(details, '{machine}', (details -> 'machine') || jsonb_build_object('connected', false, 'seen_at', ?::text)),
                offline_host = ?, offline_last_seen_at = ?
              SQL
      announce!
    end

    def bound!(client_id, revoker: Enrollment.method(:revoke))
      return if self.client_id == client_id

      revoker.call(tenant, self.client_id) if self.client_id.present?
      self.details = details.to_h.merge("client_id" => client_id).except("machine", MINTED)
      self.check_error = nil
      self.checked_at = nil
      save!
      announce!
    end

    def unenroll!(revoker: Enrollment.method(:revoke))
      return if client_id.blank?

      revoker.call(tenant, client_id)
      self.details = unenrolled_details
      save!
    end

    def put_away(revoker: Enrollment.method(:revoke))
      self.archived_at = Time.current
      return false unless valid?

      restore_attributes([ :archived_at ])

      PUT_AWAY_TRIES.times do
        client = Machine.find(id).client_id
        revoker.call(tenant, client) if client.present?

        done = transaction do
          held = Machine.lock.find(id)
          next nil unless held.client_id == client

          held.archived_at = Time.current
          held.details = held.unenrolled_details if client.present?
          held.save && held.put_away_shared!
        end
        next if done.nil?

        reload
        return done
      end

      errors.add(:base, "#{key} enrolled again while it was being put away. Try again")
      false
    rescue Resource::Failed => e
      errors.add(:base, "#{e.message}, so #{key} stays attached and xixo link on it keeps signing in. Try again once masks answers")
      false
    end

    def forgotten!(client)
      transaction do
        held = Machine.lock.find(id)
        next unless held.client_id == client

        held.details = held.unenrolled_details
        held.save!
      end
      reload
    end

    def relinked!(request, client_id, revoker: Enrollment.method(:revoke))
      before = self.client_id
      revoker.call(tenant, before) if before.present? && before != client_id

      update!(details: details.to_h.except("unenrolled").merge(
        "client_id" => client_id,
        "approved" => { "by" => request.decided_by, "at" => request.decided_at&.utc&.iso8601, "own" => request.own? || nil }.compact,
        "about" => request.details.to_h.except("off", "own").merge("folders" => request.folders, "writable" => request.writable),
        "plan" => request.off.index_with(false)
      ))
      self
    end

    def managed_by?(grant)
      super || linked_by?(grant)
    end

    def own?
      details.to_h.dig("approved", "own") == true
    end

    def owner
      details.to_h.dig("approved", "by") if own?
    end

    def linked_by?(grant)
      speaking = grant&.speaks_for

      speaking.present? && own? && owner == speaking && operators.include?(speaking)
    end

    def kept_from!(grant)
      return unless own?
      return if grant&.speaks_for.present? && operators.include?(grant.speaks_for)

      raise Resource::Refused, "#{key} belongs to the person who linked it up, so only they reach what is on it"
    end

    def unenrolled_details
      details.to_h.except("client_id").merge("unenrolled" => { "client_id" => client_id, "at" => now_stamp })
    end

    private

      def operators_chosen_by_its_owner
        before = Array(details_in_database.to_h["operators"])
        return if before == operators || Current.grant.nil? || linked_by_before?(Current.grant)

        errors.add(:base, "#{key} belongs to the person who linked it up, so only they choose who operates it")
      end

      def linked_by_before?(grant)
        grant.speaks_for.present? && owner == grant.speaks_for && Array(details_in_database.to_h["operators"]).include?(grant.speaks_for)
      end

      def shared_by_everyone
        errors.add(:owner_subject, "cannot be set on a machine, which an administrator attaches for everyone") if personal?
      end

      def put_away_now?
        destroyed? || (saved_change_to_archived_at? && archived_at.present?)
      end

      def client_replaced?
        before = details_before_last_save.to_h["client_id"]

        before.present? && before != client_id
      end

      def hang_up
        clients = [ details_before_last_save.to_h["client_id"] ]
        clients << client_id if put_away_now?

        clients.compact.uniq.each do |client|
          ActionCable.server.remote_connections.where(tenant: tenant, grant: nil, machine: self, client_id: client)
                     .disconnect(reconnect: false)
        end
      end

      def live?(held)
        held["connected"] == true && Time.iso8601(held["seen_at"].to_s) > QUIET_AFTER.ago
      rescue ArgumentError
        false
      end

      def asked(verb, args, within: nil)
        raise Resource::Offline, "#{key}: xixo link is not connected" unless connected?

        exchange = LinkExchange.apart do
          raise Resource::Failed, "#{key}: xixo link already has #{LinkExchange::MOST_OPEN} questions open" if LinkExchange.crowded?(self)

          LinkExchange.create!(resource_id: id, request: SecureRandom.uuid, verb: verb)
        end
        tell(exchange, verb, args, within)
        exchange
      end

      def streamed(verb, args)
        exchange = asked(verb, args)

        Stream.new(self, exchange) { tell(exchange, verb, args, nil) }
      end

      def tell(exchange, verb, args, within)
        message = { "request" => exchange.request, "verb" => verb, "args" => args.presence || {} }
        message["within"] = within.to_f if within
        LinkChannel.broadcast_to(self, message)
      end

      def held(io)
        raise Resource::Failed, "#{key}: xixo link already has #{LinkExchange::MOST_OPEN} questions open" if LinkExchange.crowded?(self)
        too_big! if io.respond_to?(:size) && io.size.to_i > LinkExchange::MOST_RECEIVED

        blob = io.respond_to?(:blob) && io.blob ? io.blob : kept(io)

        if blob.byte_size > LinkExchange::MOST_RECEIVED
          blob.purge unless ActiveStorage::Attachment.exists?(blob_id: blob.id)
          too_big!
        end

        exchange = LinkExchange.create!(resource_id: id, request: SecureRandom.uuid, verb: LinkExchange::UPLOAD,
                                        blob_id: blob.id, received: blob.byte_size)

        { "upload" => exchange.request, "size" => blob.byte_size }
      end

      def kept(io)
        ActiveStorage::Blob.create_and_upload!(io: io, filename: "upload", content_type: "application/octet-stream",
                                               identify: false)
      end

      def too_big!
        raise Resource::Failed, "#{key}: an upload is larger than #{LinkExchange::MOST_RECEIVED} bytes"
      end

      def awaited(exchange, verb, within, started_within = nil, &again)
        LinkExchange.apart { waited(exchange, verb, within, started_within, &again) }
      end

      def waited(exchange, verb, within, started_within)
        deadline = within.from_now
        starts_by = started_within&.from_now
        ask_again_at = asked_again_after.from_now if starts_by
        @pause = POLLED_EVERY

        loop do
          held = LinkExchange.uncached { LinkExchange.find(exchange.id) }
          return held.result if held.answered?
          raise Refusal, "#{key}: xixo link said #{held.error}" if held.refused?

          if starts_by && held.started?
            deadline = held.started_at + within
            starts_by = nil
          elsif starts_by && Time.current > starts_by
            held.refuse!("not started in #{started_within.inspect}")
            raise NotStarted, "#{key}: xixo link did not start #{verb} in #{started_within.inspect}"
          elsif starts_by && Time.current > ask_again_at && block_given?
            yield
            ask_again_at = asked_again_after.from_now
          end

          if Time.current > deadline
            held.refuse!("no answer in #{within.inspect}")
            raise Resource::Unreachable, "#{key}: xixo link did not answer #{verb} in #{within.inspect}"
          end

          waiting
          @pause = [ @pause * 1.5, MOST_POLLED_EVERY ].min
        end
      end

      def planned_about
        return about unless heard_from?

        about.merge("readers" => extractors, "services" => Array(machine["services"]))
      end

      def planned_folders
        heard_from? ? offered_folders : Array(about["folders"])
      end

      def planned_writable
        heard_from? ? Array(machine["writable"]) : Array(about["writable"])
      end

      def served_parts
        gpu = Parts.gpu_for_models(planned_about)

        parts.filter_map do |part|
          next unless part["state"] == "running" && part["port"].present?

          roles = Parts.roles_served(part["name"], gpu)
          next if roles.nil?

          { "kind" => Parts::KINDS.fetch(part["name"]), "port" => part["port"], "part" => part["name"], "models" => roles }
        end
      end

      def found_key(service)
        base = local? ? service["kind"] : "#{service['kind']}-#{key}"
        taken = Resource.where("resources.key = ? OR resources.key LIKE ?", base, "#{Resource.sanitize_sql_like(base)}-%").pluck(:key)

        ([ base ] + (2..).lazy.map { |n| "#{base}-#{n}" }.first(taken.size + 1)).find { |held| !taken.include?(held) }
      end

      def merge_machine!(held)
        Resource.where(id: id).update_all([ <<~SQL.squish, held.to_json ])
          details = jsonb_set(details, '{machine}', COALESCE(details -> 'machine', '{}'::jsonb) || ?::jsonb)
        SQL
      end

      def now_stamp
        Time.current.utc.iso8601
      end

      def seen_days
        Uptime.noted(machine["seen_days"])
      end
  end
end
