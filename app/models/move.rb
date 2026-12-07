class Move < ApplicationRecord
  include TenantScoped

  STATUSES = %w[waiting done failed].freeze
  AT_ONCE = 3
  LASTS = 3.days

  Progress = Data.define(:files, :files_done, :files_failed, :bytes, :bytes_done)

  belongs_to :run
  belongs_to :source, class_name: "Resource"
  belongs_to :destination, class_name: "Resource"
  belongs_to :feed, optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :waiting, -> { where(status: "waiting") }
  scope :failed, -> { where(status: "failed") }

  def self.start!(grant:, destination:, into: nil, source: nil, path: nil, feeds: nil, from: nil, keep: false)
    movable!(destination, grant)
    into = folder_inside!(into, "into")
    selector = { "destination_id" => destination.id, "into" => into, "keep" => (true if keep) }.compact
    left = ->(held) { keep ? copyable!(held, grant) : movable!(held, grant) }

    if source
      raise ArgumentError, "a move takes a folder or a selection of files, not both" if feeds.present?
      raise ArgumentError, "the files already live in #{destination.key}" if source.id == destination.id

      left.call(source)
      selector = selector.merge("source_id" => source.id, "root" => source.inner(folder_inside!(path, "path")))
    else
      raise ArgumentError, "a move takes a folder or a selection of files" if feeds.blank?

      reader = grant&.speaks_for
      sources = (from ? [ from ] : sources_of(feeds, reader, destination)).each(&left)
      selector = selector.merge("feeds" => feeds.to_h, "reader" => reader, "sources" => sources.map(&:id))
    end

    run = Run.start!(kind: "move", resource: destination, selector: selector, deadline: LASTS.from_now)
    PlanMoveJob.perform_later(run.tenant_id, run.id)
    run
  end

  def self.movable!(resource, grant)
    operated!(resource, grant)
    resource.movable!
  end

  def self.copyable!(resource, grant)
    operated!(resource, grant)
    resource.copyable!
  end

  def self.operated!(resource, grant)
    unless resource.is_a?(Resource::Filesystem) && resource.machine
      raise Resource::Refused, "#{resource.key} is not a folder on a machine running xixo link, so files do not move in or out of it"
    end

    return if resource.machine.operated_by?(grant)

    raise Resource::Refused, "only an operator of #{resource.machine.key} moves files in or out of #{resource.key}. " \
                             "An administrator lists who operates it on the Resources page"
  end

  def self.sources_of(feeds, reader, destination)
    chosen = Feed.referenced.readable_to(reader).matching(feeds.to_h.merge("reader" => reader))
    held = Reference.originals.where(gone_at: nil, feed_id: chosen.select(:id)).where.not(resource_id: destination.id)
    found = Resource::Filesystem.where(id: held.select(:resource_id)).where.not(via_id: nil).to_a
    raise ArgumentError, "none of those files lives in another folder on a machine running xixo link" if found.empty?

    found
  end

  def self.carried_as(machine, folder, path)
    "move:#{machine.id}:#{File.join(folder, path).unicode_normalize(:nfc).downcase}"
  end

  def self.folder_inside!(path, named)
    held = path.to_s.delete_prefix("/").chomp("/")
    return "" if held.empty?
    return held if Resource::Filesystem.inside?(held)

    raise ArgumentError, "#{named} names a folder inside the resource, such as Photos/2019"
  end

  def self.progress(run_id)
    counted = where(run_id: run_id).group(:status).pluck(:status, Arel.sql("count(*)"), Arel.sql("coalesce(sum(size), 0)::bigint"))
    held = counted.to_h { |status, files, bytes| [ status, [ files, bytes ] ] }
    done = held.fetch("done", [ 0, 0 ])

    Progress.new(
      files: counted.sum { |row| row[1] }, files_done: done[0], files_failed: held.fetch("failed", [ 0, 0 ])[0],
      bytes: counted.sum { |row| row[2] }, bytes_done: done[1]
    )
  end

  def self.planned!(run, source, entries, destination:, target:, feed: nil)
    now = Time.current
    rows = entries.map do |entry|
      {
        tenant_id: run.tenant_id, run_id: run.id, source_id: source.id, destination_id: destination.id,
        feed_id: feed&.id, path: entry.path, target: target.call(entry.path), size: entry.size,
        modified_at: entry.modified_at, status: "waiting", created_at: now, updated_at: now
      }
    end

    insert_all(rows, unique_by: %i[run_id source_id path]) if rows.any?
  end

  def keep? = run.selector.to_h["keep"] == true

  def carry!
    return self unless status == "waiting"

    alone { carried! }
  rescue Resource::Unusable
    raise
  rescue Resource::Failed, Resource::Refused => e
    raise Resource::Offline, e.message unless source.machine.connected? && destination.machine.connected?

    failed!(e.message)
  end

  private

    def alone
      keys = [ Move.carried_as(source.machine, source.folder, path), Move.carried_as(destination.machine, destination.folder, target) ]

      self.class.connection_pool.with_connection do |connection|
        taken = []

        begin
          keys.each do |key|
            break unless connection.select_value("SELECT pg_try_advisory_lock(hashtextextended(#{connection.quote(key)}, 0))")

            taken << key
          end

          next failed!("another move is carrying #{path} or writing #{target}, so #{path} stays where it is") if taken.size < keys.size

          yield
        ensure
          taken.each { |key| connection.select_value("SELECT pg_advisory_unlock(hashtextextended(#{connection.quote(key)}, 0))") }
        end
      end
    end

    def carried!
      landed = destination.entry_at(target)
      landed ? kept_if_same!(landed) : Resource::Machine::Relay.new(
        from: source.machine, folder: source.folder, path: path, size: size,
        to: destination.machine, into: destination.folder, target: target, modified_at: modified_at
      ).copy!

      copied = destination.hashed(target, size: size)
      return mismatched!(copied, landed) unless copied["size"] == size

      left!(copied, landed)
    end

    def kept_if_same!(landed)
      there = destination.hashed(target, size: size) if landed.size == size
      here = source.hashed(path, size: size) if there

      if there && there["file"] && there["file"] == here["file"]
        raise Resource::Failed, "#{target} on #{destination.key} is #{path} on #{source.key} itself, so it stays where it is"
      end

      return if there && there["sha256"] == here["sha256"]

      raise Resource::Failed, "#{destination.key} already holds another file at #{target}, so #{path} stays where it is"
    end

    def mismatched!(copied, landed)
      destination.removed!(target, sha256: copied["sha256"], size: copied["size"]) unless landed

      failed!("#{destination.key} holds #{copied['size']} bytes of #{target}, not #{size}, so #{path} stays where it is")
    end

    def left!(copied, landed)
      return copied!(copied["sha256"]) if keep?

      begin
        source.removed!(path, sha256: copied["sha256"], size: copied["size"], prune: true)
      rescue Resource::Machine::Refusal => e
        return failed!("#{path} is gone from #{source.key}, so its copy stays at #{target} on #{destination.key}") unless landed || source.entry_at(path)

        destination.removed!(target, sha256: copied["sha256"], size: copied["size"]) unless landed
        return failed!("#{path} stays on #{source.key}, since #{e.message.sub(/\A[^:]+: /, '')}")
      end

      catalogued!(copied["sha256"])
      update!(status: "done", sha256: copied["sha256"], error: nil)
      self
    end

    def catalogued!(sha256)
      moving = Reference.originals.find_by(resource_id: source_id, locator_key: path)
      return if moving.nil?

      located = destination.locator_for(Resource::Filesystem::Entry.new(path: target, size: size,
                                                                         modified_at: modified_at || Time.current))

      Reference.transaction do
        landed = Reference.find_by(resource_id: destination_id, locator_key: target)
        if landed && landed.id != moving.id
          left_behind = landed.feed
          landed.destroy!
          left_behind.reload.destroy_if_empty! unless left_behind.id == moving.feed_id
        end

        moving.update!(resource_id: destination_id, locator_key: target, locator: located,
                       version: destination.version_for(located), digest: sha256, gone_at: nil, seen_at: Time.current)
      end

      update_columns(feed_id: moving.feed_id)
    end

    def copied!(sha256)
      original = Reference.originals.find_by(resource_id: source_id, locator_key: path)

      if original
        located = destination.locator_for(Resource::Filesystem::Entry.new(path: target, size: size,
                                                                           modified_at: modified_at || Time.current))
        Reference.record!(feed: original.feed, resource: destination, locator: located, locator_key: target)
                 .update_columns(digest: sha256, gone_at: nil, seen_at: Time.current)
        update_columns(feed_id: original.feed_id)
      end

      update!(status: "done", sha256: sha256, error: nil)
      self
    end

    def failed!(error)
      update!(status: "failed", error: Redaction.scrub(error.to_s).truncate(500))
      self
    end
end
