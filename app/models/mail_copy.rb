class MailCopy
  MIME = EmailPreview::MIME
  FOLDER = "Mail".freeze
  SHELF = "Kept mail".freeze
  NAME = 80

  attr_reader :reference

  def self.owed
    kept = Reference.originals.where(resource: Resource.stores, mime: MIME).select(:feed_id)

    Reference.originals.where(resource: Resource::Imap.active, mime: MIME, gone_at: nil).where.not(feed_id: kept)
  end

  def self.of(feed)
    feed.references.find do |held|
      held.role == Reference::ORIGINAL && held.mime == MIME && held.gone_at.nil? &&
        !held.resource.is_a?(Resource::Imap) && held.at_hand?
    end
  end

  def self.room?(mailbox)
    mailbox.personal? || Resource.stores.taking(MIME).exists?(owner_subject: nil, for_operators: mailbox.for_operators?)
  end

  def initialize(reference, mailbox: reference.resource)
    @reference = reference
    @mailbox = mailbox
  end

  def keep!
    store = store_for(reference.size.to_i)
    return nil if store.nil?

    bytes = source
    digest = Fingerprint.of(bytes)
    key = path_in(store)
    locator = store.upload(key, StringIO.new(bytes))

    reference.fingerprinted!(digest) if reference.digest.nil?
    recorded(store, key, locator, bytes.bytesize, digest)
  end

  def store_for(size)
    taking = Resource.stores.taking(MIME, size: size)
                     .where(owner_subject: @mailbox.owner_subject, for_operators: @mailbox.for_operators?)
                     .includes(:via).order(:key).select(&:takes_uploads?)
    chosen = taking.find(&:default_storage?) || taking.find(&:default_large_files?) || taking.first
    chosen ||= shelf if @mailbox.personal?

    chosen if chosen && !chosen.down? && chosen.via.try(:connected?) != false
  end

  def shelf
    owner = @mailbox.owner_subject
    key = "kept-mail-#{Digest::SHA256.hexdigest(owner).first(8)}"

    Resource::Database.find_by(key: key, owner_subject: owner) ||
      Resource::Database.create!(key: key, name: SHELF, owner_subject: owner)
  end

  private

    def source
      io = @mailbox.reading { @mailbox.download(reference.locator) }
      io.read.to_s
    ensure
      io.close if io.respond_to?(:close)
    end

    def path_in(store)
      feed = reference.feed
      sent = feed.sent_at || reference.created_at
      named = feed.title.to_s.parameterize.first(NAME).presence || "message"
      path = [ FOLDER, @mailbox.key.parameterize.presence || "mailbox", sent.utc.strftime("%Y"),
               "#{sent.utc.strftime('%Y-%m-%d')}-#{named}-#{feed.id}.eml" ].join("/")

      store.landing(Intake.key_for(path))
    end

    def recorded(store, key, locator, size, digest)
      copy = Reference.find_or_initialize_by(resource: store, locator_key: key)

      copy.feed = reference.feed
      copy.role = Reference::ORIGINAL
      copy.locator = locator
      copy.mime = MIME
      copy.size = size
      copy.version = store.version_for(locator)
      copy.analyzed_at = reference.analyzed_at
      copy.digest = digest
      copy.save!
      copy
    end
end
