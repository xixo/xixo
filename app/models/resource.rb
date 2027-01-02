class Resource < ApplicationRecord
  class Failed < StandardError
    prepend Redaction::Message
  end

  class Unusable < Failed; end
  class Skipped < Failed; end
  class Offline < Unusable; end
  class Unreachable < Failed; end
  class Refused < ArgumentError; end
  class Full < Failed; end

  include TenantScoped

  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  has_many :references, dependent: :destroy

  belongs_to :via, class_name: "Resource", optional: true
  has_many :reached_through, class_name: "Resource", foreign_key: :via_id,
                             inverse_of: :via, dependent: :restrict_with_error

  DECLARATIONS = Rails.root.join("config/resources.yml")

  MINIMUM_SYNC_INTERVAL = 1.minute
  SYNC_ABANDONED_AFTER = 6.hours
  CHECKED_EVERY = 6.hours
  FAILING_CHECKED_EVERY = 10.minutes
  PROBE_ABANDONED_AFTER = 15.minutes
  MAX_HOPS = 4
  MAX_TEXT = 100_000
  GLIMPSE_BYTES = MAX_TEXT * 4
  STREAMED = 64.kilobytes
  DEFAULTABLE = { storage: :default_storage, inference: :default_inference }.freeze
  INTERNAL = { children: "Extracted children", derived: "Previews and thumbnails" }.freeze
  INTERNAL_MARK = "internal".freeze
  ADDRESSED_BY = %w[url endpoint base_url host].freeze
  NOBODY = "xixo:nobody".freeze
  LOCKED = %w[key type details credentials via_id archived_at locked byte_limit for_operators].freeze
  HOST = /\A[a-z0-9][a-z0-9-]{0,62}(?:\.[a-z0-9][a-z0-9-]{0,62})*\z/
  OPERATED = <<~SQL.squish.freeze
    resources.via_id IN (
      SELECT operated.id FROM resources operated
      WHERE operated.type = 'machine' AND jsonb_exists(operated.details -> 'operators', ?)
    )
  SQL

  TYPES = %w[
    s3 filesystem webdav caldav carddav imap rss web openai-compatible oauth-google database
    search curl mcp github notion slack microsoft-graph git repository weather places musicbrainz video-details feedback machine
  ].freeze

  validates :key, presence: true,
                  uniqueness: { scope: [ :tenant_id, :type ], case_sensitive: true }
  validates :sync_interval, numericality: {
    greater_than_or_equal_to: MINIMUM_SYNC_INTERVAL.to_i
  }, allow_nil: true
  validate :an_internal_key_is_only_the_apps_own
  validate :an_internal_store_stays_as_xixo_keeps_it
  validate :only_a_syncable_resource_keeps_a_schedule
  validate :a_default_is_a_resource_that_can_be_one
  validate :via_is_a_transport
  validate :via_is_honored
  validate :via_carries_it
  validate :via_is_this_tenants
  validate :via_leads_somewhere
  validate :a_transport_in_use_is_not_archived
  validate :only_a_folder_on_a_machine_is_held_for_its_operators
  validate :a_locked_resource_changes_only_where_it_is_declared
  validates :byte_limit, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  attr_accessor :declaring

  before_validation :keep_the_usual_schedule, on: :create
  before_save :start_the_schedule, if: :sync_interval_changed?
  before_save :mirror_what_it_serves
  after_commit :summarize_what_went_without, on: %i[create update], if: :newly_inferring?

  scope :active, -> { where(archived_at: nil) }
  scope :attended, -> { where.not(type: "database", key: INTERNAL.keys.map(&:to_s)) }
  scope :external, -> { where.not(type: "database").or(where.not(key: INTERNAL.keys.map(&:to_s))) }
  scope :shared, -> { where(owner_subject: nil, for_operators: false) }
  scope :landing_for, ->(grant) {
    next shared if grant&.speaks_for.blank?

    held = where(owner_subject: nil)
    held.where(for_operators: false).or(held.where(for_operators: true).where(OPERATED, grant.speaks_for))
  }
  scope :reachable_by, ->(grant) {
    held = where(owner_subject: [ nil, grant&.speaks_for ].uniq, for_operators: false)
    next held if grant&.speaks_for.blank?

    held.or(where(for_operators: true).where(OPERATED, grant.speaks_for))
  }
  scope :managed_by, ->(grant) {
    next reachable_by(grant) if grant&.administers?

    grant&.speaks_for.present? ? where(owner_subject: grant.speaks_for) : none
  }
  scope :visible_to, ->(grant) { attended.active.reachable_by(grant) }
  scope :scheduled, -> { active.where.not(sync_interval: nil) }
  scope :not_syncing, -> {
    where(sync_started_at: nil).or(where(sync_started_at: ...SYNC_ABANDONED_AFTER.ago))
  }
  scope :probing, -> { where(probing_since: PROBE_ABANDONED_AFTER.ago..) }
  scope :online, -> { where(offline_host: nil) }
  scope :due_for_sync, -> { scheduled.not_syncing.online.where(next_sync_at: ..Time.current) }
  scope :due_for_check, -> {
    attended.active.not_syncing.where(checked_at: nil)
      .or(attended.active.not_syncing.where(checked_at: ...CHECKED_EVERY.ago))
      .or(attended.active.not_syncing.where.not(check_error: nil).where(checked_at: ...FAILING_CHECKED_EVERY.ago))
      .or(attended.active.not_syncing.where.not(offline_host: nil).where(checked_at: ...FAILING_CHECKED_EVERY.ago))
  }

  class << self
    def credential_fields
      attaching[:fields].select { |field| field[:secret] || field[:held] == :credentials }.map { |field| field[:name] }
    end

    def transport!(key, grant)
      capable_of(:transport).reachable_by(grant).find_by(key: key.to_s) ||
        raise(Refused, "#{key} is not a transport here")
    end

    def synced_every
      nil
    end

    def told(error)
      error.message.to_s.strip.presence || error.class.name.demodulize.underscore.humanize
    end

    def sti_name
      return super if self == Resource

      name.demodulize.underscore.dasherize
    end

    def find_sti_class(type_name)
      return super if type_name.include?("::")

      const_get("Resource::#{type_name.tr('-', '_').camelize}")
    end

    def serves(*names)
      @serves = names.map(&:to_s) if names.any?
      @serves ||= []
    end

    def accepts(*patterns)
      @accepts = patterns.map(&:to_s) if patterns.any?
      @accepts ||= []
    end

    def up_to(bytes = nil)
      @up_to = bytes.to_i if bytes
      @up_to
    end

    def capabilities
      serves.map(&:to_sym)
    end

    def serving
      { "capabilities" => serves, "accepts" => accepts, "up_to" => up_to }.compact
    end

    def command_schema
      {}
    end

    def command_help
      {}
    end

    # What a type needs before it can answer, declared rather than written down,
    # so a form is rendered from the type instead of kept in step with it. Nil
    # means a type nobody attaches by hand.
    def attaching
      nil
    end

    def attachable
      TYPES.filter_map do |name|
        held = find_sti_class(name)

        held if held.attaching.present?
      end
    end

    def delegated?
      false
    end

    def notices_what_is_gone?
      true
    end

    def walks_changes?
      false
    end

    def routable?
      false
    end

    def addressed_by
      return unless routable?

      named = Array(attaching&.fetch(:fields)).map { |field| field[:name] }
      ADDRESSED_BY.find { |held| named.include?(held) }
    end

    def address_on(host, port: nil)
      field = addressed_by
      return if field.nil?
      return host if field == "host"

      shown = host.include?(":") ? "[#{host}]" : host
      "http://#{shown}#{":#{port}" if port}#{address_path}"
    end

    def address_path
      "/"
    end

    def declared_only?
      false
    end

    def field(name, label, kind: "string", required: false, secret: false, held: nil,
              value: nil, help: nil, placeholder: nil, options: nil, shown_when: nil, asked: required)
      {
        name: name, label: label, kind: kind, required: required, secret: secret,
        held: held || (secret ? :credentials : :details),
        value: value, help: help, placeholder: placeholder,
        options: options, shown_when: shown_when, asked: asked
      }
    end

    def capable_of(capability)
      active.serving_as(capability)
    end

    def serving_as(capability)
      where("jsonb_exists(resources.serving -> 'capabilities', ?)", capability.to_s)
    end

    ACCEPTS = <<~SQL.squish.freeze
      EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(resources.serving -> 'accepts') AS pattern
        WHERE ? LIKE replace(pattern, '*', '%')
      )
    SQL

    ROOM = <<~SQL.squish.freeze
      resources.serving ->> 'up_to' IS NULL OR (resources.serving ->> 'up_to')::bigint >= ?
    SQL

    def accepting(mime, size: nil, by: nil)
      taking(mime, size: size).landing_for(by)
    end

    ARRIVING = <<~SQL.squish.freeze
      COALESCE((
        SELECT SUM(arriving.size) FROM direct_uploads arriving
        WHERE arriving.resource_id = resources.id AND arriving.expires_at > now()
      ), 0)
    SQL

    SPACE = <<~SQL.squish.freeze
      resources.byte_limit IS NULL OR resources.byte_limit >= ? + #{ARRIVING} + COALESCE((
        SELECT SUM(placed.size) FROM feed_references placed WHERE placed.resource_id = resources.id
      ), 0)
    SQL

    WAITING = <<~SQL.squish.freeze
      COALESCE((
        SELECT SUM(blobs.byte_size) FROM active_storage_attachments waiting
        JOIN active_storage_blobs blobs ON blobs.id = waiting.blob_id
        JOIN feeds ON feeds.id = waiting.record_id
        WHERE waiting.record_type = 'Feed' AND waiting.name = 'upload' AND feeds.tenant_id = resources.tenant_id
      ), 0)
    SQL

    def taking(mime, size: nil)
      scope = active.where(ACCEPTS, mime.to_s)

      size.nil? ? scope : scope.where(ROOM, size.to_i).where(SPACE, size.to_i)
    end

    def with_space_beside_what_waits(size)
      where("resources.byte_limit IS NULL OR resources.byte_limit >= ? + #{WAITING} + #{ARRIVING} + COALESCE((
        SELECT SUM(placed.size) FROM feed_references placed WHERE placed.resource_id = resources.id
      ), 0)".squish, size.to_i)
    end

    def full_for(mime, size:)
      stores.active.where(ACCEPTS, mime.to_s).where(ROOM, size.to_i).where.not(byte_limit: nil).order(:key).first
    end

    def stores
      capable_of(:storage).where.not(key: INTERNAL.keys.map(&:to_s))
    end

    def placeable(mime, size: nil, by: nil)
      stores.accepting(mime, size: size, by: by)
    end

    def internal!(key)
      held = Resource::Database.find_by(key: key.to_s) || Resource::Database.create_or_find_by!(key: key.to_s) do |made|
        made.name = INTERNAL.fetch(key.to_sym)
        made.details = { INTERNAL_MARK => true }
      end
      held.name ||= INTERNAL.fetch(key.to_sym)
      held.details = held.details.to_h.merge(INTERNAL_MARK => true)
      held.save! if held.changed?
      held
    end

    def declarations
      held = DECLARATIONS.exist? ? YAML.safe_load(ERB.new(DECLARATIONS.read).result, aliases: true).to_h : {}

      held[Rails.env].to_h
    end

    # Reconciles what the deployment declares, never what somebody attached — a
    # declaration this file drops is left standing rather than deleted underneath
    # whoever is using it.
    def declare!(held = declarations)
      held.filter_map do |key, spec|
        spec = spec.to_h.stringify_keys
        klass = find_sti_class(spec.fetch("type"))

        settled(klass.find_or_initialize_by(key: key.to_s), klass, spec)
      end
    end

    def settled(resource, klass, spec)
      details, credentials = klass.declared_only? ? [ {}, {} ] : Settings.for(klass, tenanted(spec["settings"]))

      resource.name = spec["name"].presence || key_titled(resource.key)
      resource.details = details
      resource.credentials = credentials
      resource.via = declared_via(spec["via"])
      resource.sync_interval = spec["sync_interval"] if spec.key?("sync_interval")
      resource.locked = spec["locked"] == true
      resource.byte_limit = spec["limit"].presence
      resource.declaring = true
      resource.save!
      resource.declaring = false

      DEFAULTABLE.each_key do |capability|
        resource.make_default_for!(capability) if spec["default_#{capability}"] && default_for(capability).nil?
      end

      resource
    end

    def tenanted(settings)
      return settings if Current.tenant.nil?

      settings.to_h.transform_values do |value|
        value.is_a?(String) ? value.gsub(Filesystem::TENANT, Current.tenant.subdomain) : value
      end
    end

    def declared_via(key)
      return nil if key.blank?
      return Resource::Machine.local! if key.to_s == Resource::Machine::LOCAL

      Resource.capable_of(:transport).find_by!(key: key.to_s)
    end

    def key_titled(key)
      key.to_s.tr("-_", "  ").humanize
    end

    def restate!
      forget_removed!

      unscoped.in_batches.each_record do |resource|
        held = resource.served
        next if resource.serving == held

        resource.update_columns(serving: held)
      end
    end

    def forget_removed!
      removed = unscoped.distinct.pluck(:type).compact.reject { |type| known_type?(type) }
      return removed if removed.empty?

      gone = unscoped.where(type: removed)
      unscoped.where(via_id: gone.select(:id)).update_all(via_id: nil, archived_at: Time.current, updated_at: Time.current)
      Reference.where(resource_id: gone.select(:id)).delete_all
      ResourceBlob.where(resource_id: gone.select(:id)).delete_all
      Run.where(resource_id: gone.select(:id)).delete_all
      gone.delete_all

      removed
    end

    def known_type?(type)
      find_sti_class(type)
      true
    rescue NameError, ActiveRecord::SubclassNotFound
      false
    end

    def browser(grant)
      capable_of(:browser).reachable_by(grant).order(Arel.sql("resources.owner_subject NULLS FIRST"), :id).first
    end

    def default_for(capability)
      active.find_by(DEFAULTABLE.fetch(capability) => true)
    end

    def default_for!(capability)
      default_for(capability) ||
        raise(ArgumentError, "this tenant has no default #{capability} resource")
    end

    def out_of_reach(grant)
      where.not(id: reachable_by(grant)).ids.to_set
    end

    def default_storage = default_for(:storage)
    def default_large_files = active.find_by(default_large_files: true)
    def default_storage! = default_for!(:storage)
    def default_inference = default_for(:inference)
    def default_inference! = default_for!(:inference)

    def for_role(role)
      return best_inference(surely: :surely_sees?) { |resource| resource.serves_role?(role) } if role.to_s == "vision"

      best_inference { |resource| resource.serves_role?(role) }
    end

    def sharing_role(role, chosen: for_role(role))
      return [] if chosen.nil?

      model = chosen.model_for(role)
      capable_of(:inference).shared.order(:id).select do |resource|
        resource == chosen || (resource.serves_role?(role) && resource.try(:ready?) && resource.model_for(role) == model)
      end
    end

    def for_declared_role(role, fall_back: true)
      best_inference(fall_back:) { |resource| resource.declares_role?(role) }
    end

    def best_inference(fall_back: true, surely: nil)
      candidates = capable_of(:inference).shared.order(:id).select { |resource| yield(resource) }
      pool = (surely ? candidates.select { |resource| resource.public_send(surely) } : []).presence || candidates
      chosen = pool.find(&:default_inference?) || pool.first
      return chosen unless fall_back && chosen&.down?

      (pool + candidates).find { |resource| !resource.down? } || chosen
    end
  end

  def capabilities
    self.class.capabilities
  end

  def internal?
    is_a?(Resource::Database) && INTERNAL.key?(key.to_s.to_sym) && details.to_h[INTERNAL_MARK] == true
  end

  def storage?
    capabilities.include?(:storage)
  end

  def inference?
    capabilities.include?(:inference)
  end

  def transport?
    capabilities.include?(:transport)
  end

  def storage!
    raise ArgumentError, "#{key} is not storage — it cannot be an export destination" unless storage?

    self
  end

  def serves_role?(_role)
    false
  end

  def time_allowed
    nil
  end

  def declares_role?(_role)
    false
  end

  def carries?(_resource)
    true
  end

  def reach!(_target)
    raise NotImplementedError, "#{self.class.sti_name} is not a transport"
  end

  def covers
    []
  end

  def offline_peer(_host)
    nil
  end

  def discovered(services: false)
    []
  end

  def target_host
    field = self.class.addressed_by
    held = field && details.to_h[field].to_s.strip
    return if held.blank?

    normalized_host(held.include?("://") ? URI.parse(held).host : held.split("/").first)
  rescue URI::InvalidURIError
    nil
  end

  def normalized_host(host)
    held = host.to_s.strip.downcase.delete_prefix("[").delete_suffix("]").chomp(".")
    return if held.empty? || held.bytesize > 253

    IPAddr.new(held).to_s
  rescue IPAddr::Error
    held if held.match?(HOST)
  end

  def offline?
    offline_host.present?
  end

  def offline_reason
    return unless offline?

    seen = offline_last_seen_at ? "last seen #{offline_last_seen_at.utc.iso8601}" : "never seen"
    "#{offline_host} is offline on #{via&.key || 'its transport'}, #{seen}"
  end

  def answering!
    peer = away_peer
    return came_back! if peer.nil?

    update_columns(offline_host: peer["host_name"] || target_host, offline_last_seen_at: peer["last_seen"],
                   checked_at: Time.current, check_error: nil, probing_since: nil)
    raise Offline, offline_reason
  end

  def reached(target)
    via.present? ? via.reach!(target) : target
  end

  def through
    via&.covers
  end

  def make_default_for!(capability)
    column = DEFAULTABLE.fetch(capability)

    unless capabilities.include?(capability)
      raise ArgumentError, "#{key} is not #{capability} — it cannot be the default"
    end

    shown_to_everyone!

    transaction do
      Resource.where(column => true).where.not(id: id).update_all(column => false)
      update!(column => true)
    end

    self
  end

  def shown_to_everyone!
    return unless for_operators?

    via.hold_for!(self, everyone: true, grant: Current.grant)
    reload
  end

  def make_default!(named = nil)
    if named.to_s == "large_files"
      make_default_large_files!
      return :large_files
    end

    served = DEFAULTABLE.keys & capabilities
    raise ArgumentError, "#{key} serves neither storage nor inference, so it is no default" if served.empty?
    raise ArgumentError, "#{key} serves #{served.to_sentence}; say which it is the default for" if named.blank? && served.many?

    capability = named.present? ? served.find { |held| held.to_s == named.to_s } : served.first
    raise ArgumentError, "#{key} does not serve #{named}" if capability.nil?

    make_default_for!(capability)
    capability
  end

  def make_default_large_files!
    raise ArgumentError, "#{key} is not storage, so big files cannot land there" unless storage?

    shown_to_everyone!

    transaction do
      Resource.where(default_large_files: true).where.not(id: id).update_all(default_large_files: false)
      update!(default_large_files: true)
    end

    self
  end

  def takes_uploads?
    true
  end

  def landing(path)
    path
  end

  def direct?
    false
  end

  def direct_as(_size, parts: false, fingerprinted: false)
    nil
  end

  def ticket(_key, size:, mime:, digest: nil, expires_in: nil)
    raise Refused, "#{key} takes no upload straight from a browser or a phone"
  end

  def arrived(_key)
    nil
  end

  def discard(_key)
    nil
  end

  def address(_locator, type:, disposition:)
    nil
  end

  def used_bytes
    references.sum(:size)
  end

  def room!(body)
    return if byte_limit.nil?

    size = body.is_a?(String) ? body.bytesize : body.size

    raise Full, "#{name.presence || key} is full" if used_bytes + size > byte_limit
  end

  def make_default_storage! = make_default_for!(:storage)
  def make_default_inference! = make_default_for!(:inference)

  def accepts
    self.class.accepts
  end

  def served
    self.class.serving
  end

  def up_to
    self.class.up_to
  end

  def accepts?(mime, size: nil)
    return false unless accepts.any? { |pattern| File.fnmatch?(pattern, mime.to_s) }

    up_to.nil? || size.nil? || size.to_i <= up_to
  end

  def describe
    {
      type: self.class.sti_name,
      key: key,
      name: name,
      capabilities: capabilities,
      accepts: accepts,
      up_to: up_to,
      commands: commands
    }.merge(command_help.present? ? { help: command_help } : {})
  end

  def commands
    self.class.command_schema
  end

  def command_help
    self.class.command_help.slice(*commands.keys)
  end

  def check!
    raise NotImplementedError, "#{key}: #{self.class.sti_name} has no check"
  end

  def check
    checked do
      answers!
      next record_check(nil) unless probes?

      update_columns(probing_since: Time.current)
      CheckResourceJob.perform_later(id)
    end
  end

  def probe
    checked do
      check!
      record_check(nil)
    end
  end

  def answers!
    check!
  end

  def probes?
    false
  end

  def checking?
    probing_since.present? && probing_since > PROBE_ABANDONED_AFTER.ago
  end

  def healthy?
    checked_at.present? && check_error.nil? && !offline?
  end

  def down?
    needs_connect? || offline? || (checked_at.present? && check_error.present?)
  end

  def command(name, arguments = {})
    schema = self.class.command_schema[name.to_s.to_sym]
    raise ArgumentError, "#{self.class.sti_name} has no command '#{name}'" if schema.nil?

    given = arguments.to_h.symbolize_keys.slice(*schema.keys)
    missing = schema.reject { |_, type| type.end_with?("?") }.keys - given.keys
    raise ArgumentError, "'#{name}' requires #{missing.join(', ')}" if missing.any?

    public_send(:"command_#{name}", **given)
  end

  def glimpse(key, head, size)
    text = head.to_s.dup.force_encoding(Encoding::UTF_8)
    cuts = text.bytesize >= size.to_i ? [ 0 ] : (0..3)

    readable = cuts.map { |cut| text.byteslice(0, text.bytesize - cut) }.find(&:valid_encoding?)

    if readable
      { "key" => key, "size" => size.to_i, "text" => readable.truncate(MAX_TEXT) }
    else
      { "key" => key, "size" => size.to_i, "text" => nil,
        "note" => "binary — sync it into the catalog or export it instead" }
    end
  end

  def syncable?
    respond_to?(:each_page)
  end

  def version_for(locator)
    locator.to_h["etag"].presence
  end

  def mime_for(object)
    MimeType.for_filename(locator_key_for(object))
  end

  def title_for(object)
    File.basename(locator_key_for(object))
  end

  def keep!(object, cause: "sync")
    held = unchanged(object) if cause == "sync"
    return held if held

    reference = Reference.discover!(
      resource: self,
      locator: locator_for(object),
      locator_key: locator_key_for(object),
      mime: mime_for(object),
      title: title_for(object)
    )

    reference.leave! if reference.saved_change_to_changed_at? && reference.prior_digest.nil?
    reference.feed.analyze!(cause: cause) if reference.awaiting_analysis?
    fingerprint_soon if reference.prior_digest.present? && reference.digest.nil?

    if cause == "sync"
      reference.update_columns(seen_at: Time.current, gone_at: nil)
    elsif reference.gone_at
      reference.update_columns(gone_at: nil)
    end

    reference
  end

  def seen_unchanged!(objects)
    versions = objects.each_with_object({}) do |object, held|
      version = version_for(locator_for(object))
      held[locator_key_for(object)] = version if version.present?
    end
    return objects if versions.empty?

    unchanged = Reference.originals.where(resource_id: id, locator_key: versions.keys, gone_at: nil)
                         .where.not(analyzed_at: nil).pluck(:id, :locator_key, :version)
                         .select { |_, locator_key, version| versions[locator_key] == version }
    return objects if unchanged.empty?

    Reference.where(id: unchanged.map(&:first)).update_all(seen_at: Time.current)
    seen = unchanged.to_set { |_, locator_key, _| locator_key }
    objects.reject { |object| seen.include?(locator_key_for(object)) }
  end

  def fingerprint_soon
    return if @fingerprinting

    @fingerprinting = true
    DigestReferencesJob.perform_later
  end

  def unchanged(object)
    version = version_for(locator_for(object))
    return nil if version.blank?

    held = Reference.originals.find_by(resource_id: id, locator_key: locator_key_for(object), version: version, gone_at: nil)
    return nil if held.nil? || held.analyzed_at.nil?

    held.update_columns(seen_at: Time.current)
    held
  end

  def dropped
    @dropped
  end

  def reading
    @dropped = {}
    yield
  end

  def cuts?
    false
  end

  def converts?
    false
  end

  def sizes?
    false
  end

  def stream(locator, offset: 0, length: nil)
    io = download(locator)

    Enumerator.new do |yielder|
      skipped(io, offset.to_i)
      left = length

      while left.nil? || left.positive?
        chunk = io.read(left ? [ STREAMED, left ].min : STREAMED)
        break if chunk.nil? || chunk.empty?

        yielder << chunk
        left -= chunk.bytesize if left
      end
    ensure
      io.close if io.respond_to?(:close)
    end
  end

  def skipped(io, offset)
    return if offset.zero?
    return io.seek(offset) if io.respond_to?(:seek)

    while offset.positive? && (chunk = io.read([ STREAMED, offset ].min))
      offset -= chunk.bytesize
    end
  end

  def delegated?
    false
  end

  def remove!
    if archived_at.nil?
      refuse_removing!
      raise Refused, errors.full_messages.to_sentence unless put_away
    end

    delete!
  end

  def delete!
    refuse_deleting!

    held = Feed.referencing(id).pluck(:id)
    places = references.originals.count

    transaction do
      Reference.where(resource_id: id).delete_all
      Run.where(resource_id: id).delete_all
      ResourceBlob.where(resource_id: id).delete_all
      destroy!
    end

    ForgetPlacelessJob.enqueue(held, cause: key)
    places
  end

  def emptied_at
    Time.iso8601(sync_state.to_h.dig(Walk::EMPTIED, "at").to_s)
  rescue ArgumentError
    nil
  end

  def personal?
    owner_subject.present?
  end

  def operators
    for_operators? && via.respond_to?(:operators) ? via.operators : []
  end

  def readers
    return [ owner_subject ] if personal?
    return nil unless for_operators?

    operators.presence || [ NOBODY ]
  end

  def audience
    for_operators? ? :operators : owner_subject
  end

  def held_for
    return "one person" if personal?

    for_operators? ? "its operators" : "everyone"
  end

  def managed_by?(grant)
    return (grant&.administers? && operators.include?(grant.speaks_for)) || false if for_operators?
    return grant&.administers? || false if owner_subject.nil?

    grant&.speaks_for.present? && owner_subject == grant.speaks_for
  end

  def managed_by!(grant)
    return self if managed_by?(grant)

    raise Refused, "#{key} belongs to everyone here or to someone else, so you cannot change it. " \
                   "#{Grant::ADMINISTERING}"
  end

  def needs_connect?
    false
  end

  def connect_path
    nil
  end

  def syncing?
    sync_started_at.present? && sync_started_at > SYNC_ABANDONED_AFTER.ago
  end

  def put_away
    self.archived_at = Time.current
    save
  end

  def bring_back
    self.archived_at = nil
    save
  end

  def sync!
    raise ArgumentError, "#{self.class.sti_name} is not syncable" unless syncable?
    raise ArgumentError, "#{key} is a store xixo keeps for itself" if internal?
    return false unless claim_sync!

    Run.start!(kind: "sync", resource: self).tap do |run|
      SyncResourceJob.perform_later(tenant_id, id, run.id)
    end
  end

  def claim_sync!
    claimed = Resource.where(id: id).not_syncing.update_all(sync_started_at: Time.current)
    return false if claimed.zero?

    reload
    true
  end

  def abandon_sync!
    update_columns(
      sync_started_at: nil,
      next_sync_at: sync_interval.present? ? next_sync_after(Time.current) : nil
    )
  end

  def release_sync!
    finished = Time.current

    update_columns(
      sync_started_at: nil,
      synced_at: finished,
      next_sync_at: sync_interval.present? ? next_sync_after(finished) : nil,
      needs_connect_at: nil
    )
  end

  private

    def refuse_deleting!
      raise Refused, "#{key} is a store xixo keeps for itself" if internal?
      raise Refused, "#{key} is still in use; archive it before deleting it" if archived_at.nil?

      refuse_removing!
    end

    def refuse_removing!(besides: [])
      raise Refused, "#{key} is a store xixo keeps for itself" if internal?
      raise Refused, "#{key} is set by whoever runs this xixo" if locked?
      raise Refused, "#{key} is busy with a run; wait for it or cancel it" if syncing? || Run.open.exists?(resource_id: id)

      dependents = Resource.where(via_id: id).where.not(id: [ id, *besides ]).pluck(:key)
      return if dependents.empty?

      raise Refused, "#{key} cannot be deleted while #{dependents.to_sentence} " \
                     "#{dependents.one? ? 'is' : 'are'} reached through it"
    end

    protected :refuse_removing!

    def dropped!(what, said)
      (@dropped ||= {})[what.to_s] = said
    end

    def escaped_path(path)
      parts = path.to_s.split("/").reject(&:empty?)

      raise Resource::Failed, "#{key}: #{path} climbs out of the collection" if parts.intersect?(%w[. ..])

      parts.map { |part| ERB::Util.url_encode(part) }.join("/")
    end

    def within_prefix(asked, bounded: false)
      wanted = details["prefix"].to_s
      held = asked.to_s
      wanted, held = [ wanted, held ].map { |path| path.delete_prefix("/").chomp("/") } if bounded

      return wanted.presence if held.blank?
      return held if wanted.blank? || held == wanted || held.start_with?(bounded ? "#{wanted}/" : wanted)

      raise ArgumentError, "#{key}: #{asked} is outside #{wanted}"
    end

    def escaped_segment(value)
      held = value.to_s

      raise ArgumentError, "#{key}: #{value.inspect} does not name one thing" if held.empty? || held.in?(%w[. ..])

      ERB::Util.url_encode(held)
    end

    def kept(named)
      reference = keep!(object_for(named), cause: "keep")

      {
        "id" => reference.feed_id.to_s,
        "key" => reference.locator_key,
        "title" => reference.feed.title,
        "mime" => reference.mime,
        "version" => reference.version,
        "changed_at" => reference.changed_at,
        "new" => reference.previously_new_record?
      }
    end

    def an_internal_key_is_only_the_apps_own
      return unless INTERNAL.key?(key.to_s.to_sym)
      return if is_a?(Resource::Database) && details.to_h[INTERNAL_MARK] == true

      errors.add(:key, "#{key} is kept for a store xixo makes for itself")
    end

    def a_locked_resource_changes_only_where_it_is_declared
      return if declaring
      return errors.add(:locked, "is set only by whoever runs this xixo") if new_record? && locked?
      return if new_record? || !locked_in_database

      held = changes.keys & LOCKED

      errors.add(:base, "#{key} is set by whoever runs this xixo, so its #{held.map(&:humanize).map(&:downcase).to_sentence} cannot change here") if held.any?
    end

    def an_internal_store_stays_as_xixo_keeps_it
      return unless internal?

      errors.add(:archived_at, "cannot be set on #{key}, which xixo keeps for itself") if archived_at.present?
      errors.add(:sync_interval, "cannot be set on #{key}, which xixo keeps for itself") if sync_interval.present?

      DEFAULTABLE.each_value do |column|
        errors.add(column, "cannot be set on #{key}, which xixo keeps for itself") if public_send(:"#{column}?")
      end
    end

    def mirror_what_it_serves
      self.serving = served
    end

    def newly_inferring?
      return false unless inference? && archived_at.nil? && owner_subject.nil?

      previously_new_record? || saved_change_to_details? || saved_change_to_archived_at? ||
        saved_change_to_default_inference?
    end

    def summarize_what_went_without
      SummarizeUnsummarizedJob.perform_later
    end

    def checked
      through!
      answering!
      yield
      true
    rescue Offline
      false
    rescue NotImplementedError, StandardError => e
      record_check(Resource.told(e))
      false
    end

    def away_peer
      host = via && target_host
      host && via.offline_peer(host)
    end

    def came_back!
      return unless offline?

      resumed = sync_interval.present? ? { next_sync_at: [ next_sync_at, Time.current ].compact.min } : {}
      update_columns(offline_host: nil, offline_last_seen_at: nil, **resumed)
    end

    def record_check(error)
      update_columns(checked_at: Time.current, check_error: Redaction.scrub(error), probing_since: nil,
                     **(error.nil? ? { needs_connect_at: nil } : {}))
    end

    def next_sync_after(finished)
      anchor = next_sync_at || finished
      elapsed = ((finished - anchor) / sync_interval).floor + 1

      anchor + (elapsed * sync_interval)
    end

    def keep_the_usual_schedule
      self.sync_interval ||= self.class.synced_every
    end

    def start_the_schedule
      self.next_sync_at = sync_interval.present? ? (next_sync_at || Time.current) : nil
    end

    def only_a_syncable_resource_keeps_a_schedule
      return if sync_interval.nil? || syncable?

      errors.add(:sync_interval, "cannot be set on #{self.class.sti_name}, which cannot sync")
    end

    def a_default_is_a_resource_that_can_be_one
      DEFAULTABLE.each do |capability, column|
        next unless public_send(:"#{column}?")

        next errors.add(column, "cannot be set on #{key}, which is only its owner's") if personal?
        next errors.add(column, "cannot be set on #{key}, which only its machine's operators see") if for_operators?
        next if capabilities.include?(capability)

        errors.add(column, "cannot be set on #{self.class.sti_name}, which is not #{capability}")
      end
    end

    def via_is_a_transport
      return if via.nil? || via.transport?

      errors.add(:via, "#{via.key} is not a transport — nothing can be reached through it")
    end

    def via_is_honored
      return if via_id.nil? || self.class.routable?

      errors.add(:via, "cannot be set on #{self.class.sti_name}, which dials its own way")
    end

    def via_carries_it
      return if via.nil? || !via.transport? || via.carries?(self)

      errors.add(:via, "#{via.key} reaches nothing of this kind")
    end

    def through!
      via&.check!
    rescue StandardError => e
      raise Failed, "#{key} is reached through #{via.key}, which is down: #{e.message}"
    end

    def via_is_this_tenants
      return if via_id.nil?
      return if via.present? && via.tenant_id == tenant_id

      errors.add(:via, "belongs to another tenant, or does not exist")
    end

    def via_leads_somewhere
      return if via_id.nil?

      if via_id == id
        errors.add(:via, "cannot be itself")
        return
      end

      seen = [ id ].compact
      node = via
      hops = 0

      while node
        if seen.include?(node.id)
          errors.add(:via, "would make a loop through #{node.key}")
          return
        end

        seen << node.id
        hops += 1

        if hops > MAX_HOPS
          errors.add(:via, "is more than #{MAX_HOPS} hops from anything that answers")
          return
        end

        node = node.via
      end
    end

    def in_use_through_it
      Resource.active.where(via_id: id).where.not(id: id)
    end

    def only_a_folder_on_a_machine_is_held_for_its_operators
      return unless for_operators?
      return if is_a?(Resource::Filesystem) && via.is_a?(Resource::Machine) && owner_subject.nil?

      errors.add(:for_operators, "is only for a folder that a machine shares, held for no one person")
    end

    def a_transport_in_use_is_not_archived
      return unless persisted? && archived_at.present? && archived_at_changed?

      dependents = in_use_through_it.pluck(:key)
      return if dependents.empty?

      errors.add(:archived_at,
                 "cannot be set while #{dependents.to_sentence} #{dependents.one? ? 'is' : 'are'} reached through #{key}")
    end
end
