class Placement
  class Refused < ArgumentError; end
  class Nowhere < StandardError; end

  STEP = "placement".freeze

  attr_reader :feed, :analysis

  def self.candidates(feed, by: nil)
    staged = feed.staged
    return Resource.none if staged.nil?

    Resource.placeable(staged.mime, size: staged.size, by: by).order(:key)
  end

  def initialize(feed, analysis: nil)
    @feed = feed
    @analysis = analysis || feed.analyses.open.last
  end

  def now!
    returned! || directed! || oversized! || settled!
  end

  def returned!
    held = feed.references.originals.first
    return nil if held.nil? || !feed.staged?
    return nil unless candidates.exists?(held.resource_id)

    place!(held.resource, reason: "it replaces the file already at #{held.path}", by: "return")
  end

  def directed!
    wanted = feed.staged&.destination_id
    return nil if wanted.nil?

    chosen = candidates.find_by(id: wanted)
    return nil if chosen.nil?

    place!(chosen, reason: "the upload named #{chosen.key}", by: "upload")
  end

  def oversized!
    return nil if feed.staged.nil? || candidates.exists?(default_storage: true)

    chosen = candidates.find_by(default_large_files: true)
    return nil if chosen.nil? || !chosen.takes_uploads?

    place!(chosen, reason: "big files land in #{chosen.key}", by: "default")
  end

  def settled!
    return nil unless feed.reload.staged?

    taking = candidates.select(&:takes_uploads?)
    chosen = taking.find(&:default_storage?) || taking.find(&:default_large_files?) || taking.first

    raise Nowhere, "nothing accepts #{feed.staged.filename}, so it stays staged" if chosen.nil?

    place!(chosen, reason: settled_reason(chosen), by: "default")
  end

  def place!(resource, reason:, by: "agent")
    staged = feed.staged || raise(Refused, "feed #{feed.id} has nothing waiting to be placed")

    unless candidates.exists?(resource.id) && resource.takes_uploads?
      raise Refused, "#{resource.key} does not accept a #{staged.mime} of #{staged.size} bytes"
    end

    alone do
      staged = feed.reload.staged
      next feed.references.originals.first if staged.nil?

      key = unclaimed(resource, resource.landing(staged.path))
      locator = upload(resource, key, staged)
      reference = recorded(resource, key, locator, staged)

      noted(reference, reason: reason, by: by)
      feed.upload.purge
      feed.references.reset

      reference
    end
  end

  def candidates
    self.class.candidates(feed, by: analysis&.grant || Current.grant)
  end

  private

    def alone
      Feed.connection_pool.with_connection do |connection|
        key = connection.quote("placement:#{feed.id}")
        connection.select_value("SELECT pg_advisory_lock(hashtextextended(#{key}, 0))")

        begin
          yield
        ensure
          connection.select_value("SELECT pg_advisory_unlock(hashtextextended(#{key}, 0))")
        end
      end
    end

    def settled_reason(chosen)
      return "default storage" if chosen.default_storage?
      return "big files land in #{chosen.key}" if chosen.default_large_files?

      "the only place that accepts it"
    end

    def upload(resource, key, staged)
      io = staged.download
      locator = resource.upload(key, io)

      staged.source.present? ? locator.merge(Staged::SOURCE => staged.source) : locator
    ensure
      io&.close
    end

    def recorded(resource, key, locator, staged)
      reference = Reference.find_or_initialize_by(resource: resource, locator_key: key)

      reference.changed_at = Time.current if reference.persisted?
      reference.feed = feed
      reference.role = Reference::ORIGINAL
      reference.locator = locator
      reference.mime = staged.mime
      reference.size = staged.size
      reference.version = resource.version_for(locator)
      reference.analyzed_at = staged.analyzed_at
      reference.digest = staged.digest
      reference.save!
      reference
    end

    def unclaimed(resource, path)
      claimed = Reference.where(resource: resource, locator_key: path).where.not(feed_id: feed.id)
      return path unless claimed.exists?

      extension = File.extname(path)

      "#{path.delete_suffix(extension)}-#{feed.id}#{extension}"
    end

    def noted(reference, reason:, by:)
      return if analysis.nil?

      now = Time.current.iso8601(3)

      analysis.write_step!(STEP, {
        "started_at" => now, "finished_at" => now,
        "result" => { "resource" => reference.resource.key, "path" => reference.locator_key,
                      "by" => by, "reason" => reason.to_s.truncate(500) }
      })
      analysis.log_info(STEP, reference.path, by, reason)
    end
end
