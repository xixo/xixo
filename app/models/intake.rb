class Intake
  class Unusable < StandardError; end

  MAX_KEY = Feed::MAX_KEY
  MAX_NAME = 180
  MAX_NOTE = 1.megabyte
  NOTE_TITLE = 80

  Landed = Data.define(:feed, :staged, :analysis) do
    def initialize(feed:, staged: nil, analysis: nil) = super

    def duplicate = staged.nil?
  end

  Arrived = Data.define(:feed, :reference, :analysis)

  class << self
    def write!(path:, body:, mime: nil, title: nil, source: nil, cause: "upload", unique: false, grant: nil, destination: nil)
      key = key_for(path)
      type = mime.presence || MimeType.for_filename(key)
      size = body.is_a?(String) ? body.bytesize : body.size

      crowded!(type, size) unless Resource.placeable(type, size: size, by: grant).with_space_beside_what_waits(size).exists?

      digest = Fingerprint.of(body)

      feed, staged = ActiveRecord::Base.transaction do
        Fingerprint.lock!(digest) if unique

        twin = twin_of(digest, grant) if unique
        next [ twin, nil ] if twin

        held = already_at(key) || created(title.presence || File.basename(key))

        [ held, Staged.stage!(held, path: key, body: body, mime: type, source: source, digest: digest, destination: destination) ]
      end

      Recording.file!(feed, key)

      return Landed.new(feed: feed) if staged.nil?

      RenderThumbnailJob.perform_later(feed.id) if QuickThumbnail.wanted?(type, size)

      Landed.new(feed: feed, staged: staged, analysis: feed.analyze!(cause: cause))
    end

  def open!(path:, size:, mime: nil, digest: nil, grant: nil, destination: nil, parts: false)
    key = key_for(path)
    type = mime.presence || MimeType.for_filename(key)
    size = Integer(size.to_s, 10, exception: false)
    digest = digest.to_s.downcase.presence

    raise Unusable, "an upload says how many bytes it holds" if size.nil? || size.negative?
    raise Unusable, "that is not a SHA-256" if digest && !digest.match?(/\A\h{64}\z/)

    store = chosen(type, size, grant, destination)
    way = store.direct_as(size, parts: parts, fingerprinted: digest.present?)
    return nil if way.nil?

    sliced = way.is_a?(Integer)

    opened = ActiveRecord::Base.transaction do
      Fingerprint.lock!(digest) if digest

      twin = twin_of(digest, grant) if digest
      next Landed.new(feed: twin) if twin

      reserved!(store, type, size)

      DirectUpload.create!(resource: store, path: key, locator_key: unheld(store, store.landing(key)), mime: type,
                           size: size, digest: (digest unless sliced), part_size: (way if sliced), subject: grant&.subject)
    end

    opened.begin! if opened.is_a?(DirectUpload) && opened.sliced?
    opened
  end

  def close!(upload)
    store = upload.resource
    joined!(upload) if upload.sliced?
    found = store.arrived(upload.locator_key)

    raise Unusable, "nothing arrived at #{upload.path}" if found.nil?

    unless found["size"].to_i == upload.size
      upload.lapse!
      raise Unusable, "#{upload.path} arrived as #{found['size']} bytes, and #{upload.size} were promised"
    end

    feed, reference = ActiveRecord::Base.transaction do
      Fingerprint.lock!(upload.digest) if upload.digest

      reference = Reference.find_or_initialize_by(resource: store, locator_key: upload.locator_key)
      held = reference.feed || already_at(upload.path) || created(File.basename(upload.path))

      reference.changed_at = Time.current if reference.persisted?
      reference.feed = held
      reference.role = Reference::ORIGINAL
      reference.locator = found.except("size")
      reference.mime = upload.mime
      reference.size = upload.size
      reference.version = store.version_for(found)
      reference.digest = upload.digest
      reference.save!
      upload.destroy!

      [ held, reference ]
    end

    Recording.file!(feed, upload.path)
    RenderThumbnailJob.perform_later(feed.id) if QuickThumbnail.wanted?(reference.mime, reference.size)

    analysis = feed.analyze!(cause: "upload")
    Placement.new(feed, analysis: analysis).noted(reference, reason: "the upload went straight to #{store.key}", by: "upload")

    Arrived.new(feed: feed, reference: reference, analysis: analysis)
  end

    def note!(body, title: nil)
      text = body.to_s

      raise Unusable, "a note needs something in it" if text.strip.empty?
      raise Unusable, "that note is longer than #{MAX_NOTE} bytes" if text.bytesize > MAX_NOTE

      named = title.presence || first_line(text)

      write!(path: filed("notes", "#{named}.md"), body: text, mime: MimeType::NOTE, title: named)
    end

    def key_for(given)
      segments = given.to_s.tr("\\", "/").split("/").filter_map do |segment|
        cleaned = segment.gsub(/[[:cntrl:]]/, "").strip
        cleaned unless cleaned.empty? || cleaned == "." || cleaned == ".."
      end

      raise Unusable, "#{given} is not a usable path" if segments.empty?

      key = segments.join("/")

      raise Unusable, "that path is too long" if key.bytesize > MAX_KEY

      key
    end

    def filed(prefix, name, at: Time.current)
      "#{prefix}/#{at.utc.strftime('%Y%m%dT%H%M%S')}-#{named(name)}"
    end

    def named(given, fallback: "untitled")
      readable = given.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      base = File.basename(readable.tr("\\", "/")).gsub(/[[:cntrl:]]/, "").strip
      extension = File.extname(base)
      stem = base.delete_suffix(extension).parameterize.presence || fallback

      "#{stem.first(MAX_NAME)}#{extension.downcase.first(16)}"
    end

    private

    def crowded!(type, size)
      full = Resource.full_for(type, size: size)

      raise Unusable, "#{full.name.presence || full.key} is full" if full
      raise Unusable, "nowhere accepts a #{type} of #{size} bytes — attach storage on Resources"
    end

    def chosen(type, size, grant, destination)
      taking = Resource.placeable(type, size: size, by: grant).with_space_beside_what_waits(size).order(:key).select(&:takes_uploads?)

      (destination && taking.find { |store| store.id == destination.id }) ||
        taking.find(&:default_storage?) || taking.find(&:default_large_files?) || taking.first || crowded!(type, size)
    end

    def reserved!(store, type, size)
      return if store.byte_limit.nil?

      Resource.where(id: store.id).lock.pick(:id)
      crowded!(type, size) unless Resource.where(id: store.id).with_space_beside_what_waits(size).exists?
    end

    def joined!(upload)
      held = upload.resource.parts(upload.locator_key, upload.upload_id) or return
      sizes = held.to_h { |part| [ part["number"], part["size"] ] }
      missing = (1..upload.parts).count { |number| !sizes.key?(number) }

      raise Unusable, "#{missing} of #{upload.parts} parts of #{upload.path} have not arrived" if missing.positive?

      unless sizes.size == upload.parts && sizes.all? { |number, size| size == upload.length_of(number) }
        upload.lapse!
        raise Unusable, "#{upload.path} arrived in parts of another size than promised"
      end

      upload.resource.join(upload.locator_key, upload.upload_id, held)
    end

    def unheld(store, key)
      return key unless DirectUpload.waiting.exists?(resource: store, locator_key: key)

      extension = File.extname(key)

      "#{key.delete_suffix(extension)}-#{SecureRandom.hex(4)}#{extension}"
    end

      def first_line(text)
        text.lines.first.to_s.strip.delete_prefix("#").strip.truncate(NOTE_TITLE).presence || "Note"
      end

      def already_at(key)
        placed = Reference.originals.where(locator_key: key, resource: Resource.stores.shared)
                          .joins(:resource).order("resources.default_storage DESC", :id).first

        placed&.feed || waiting_at(key)
      end

      def twin_of(digest, grant)
        placed = Reference.joinable.where(digest: digest, resource: Resource.visible_to(grant).shared)
                          .order(:id).first

        placed&.feed || waiting(Staged::DIGEST, digest)
      end

      def waiting_at(key) = waiting(Staged::PATH, key)

      def waiting(field, value)
        attachment = ActiveStorage::Attachment
          .where(name: "upload", record_type: "Feed")
          .joins(:blob)
          .where("active_storage_blobs.metadata::jsonb ->> ? = ?", field, value)
          .order(:id).last

        attachment && Feed.files.find_by(id: attachment.record_id)
      end

      def created(named)
        Feed.create!(type: Feed::FILE, key: named, title: named)
      end
  end
end
