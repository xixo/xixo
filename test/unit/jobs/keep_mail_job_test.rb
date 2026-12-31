require "test_helper"
require_relative "../../support/fake_imap_server"

class KeepMailJobTest < ActiveSupport::TestCase
  setup do
    SearchIndex.reset!

    ENV["XIXO_ALLOW_PRIVATE_FETCH"] = "1"

    @server = FakeImapServer.current
    @server.reset!
    @server.deliver subject: "March invoice", body: "The invoice total is 42 pounds."

    @tenant = Tenant.create!(subdomain: "kept-#{SecureRandom.hex(4)}", name: "Kept")

    Tenant.switch(@tenant) do
      @shelf = Resource::Database.create!(key: "shelf", name: "Shelf")
      @shelf.make_default_storage!
      @mailbox = mailbox("box")
    end
  end

  teardown { ENV.delete("XIXO_ALLOW_PRIVATE_FETCH") }

  test "each email gets one copy in the default storage, filed by mailbox, year, and day" do
    sync(@mailbox)

    2.times { KeepMailJob.perform_now }

    Tenant.switch(@tenant) do
      feed = Feed.files.sole
      copy = feed.references.where(resource: @shelf).sole
      original = feed.references.where(resource: @mailbox).sole
      year = Time.current.utc.strftime("%Y")

      assert_match %r{\AMail/box/#{year}/#{year}-\d\d-\d\d-march-invoice-#{feed.id}\.eml\z}, copy.locator_key
      assert_equal "message/rfc822", copy.mime
      assert_includes copy.download.read, "The invoice total is 42 pounds."
      assert_equal copy.digest, original.reload.digest
      assert_empty MailCopy.owed
    end
  end

  test "one email that cannot be copied does not stop the emails after it" do
    sync(@mailbox)
    Tenant.switch(@tenant) do
      first = Reference.where(resource: @mailbox).sole
      gone = first.dup
      gone.feed = first.feed.dup.tap { |feed| feed.update!(key: "gone-#{SecureRandom.hex(4)}", title: "Gone") }
      gone.locator = first.locator.merge("uid" => 9999)
      gone.locator_key = "#{first.locator_key}-gone"
      gone.save!
    end

    3.times { KeepMailJob.perform_now }

    Tenant.switch(@tenant) { assert_equal 1, Reference.where(resource: @shelf).count }
  end

  test "an email is read from its copy, without asking the mailbox" do
    sync(@mailbox)
    KeepMailJob.perform_now

    Tenant.switch(@tenant) do
      @server.fetched.clear
      read = EmailReading.of(Feed.files.sole, nil)

      assert_includes read.html, "The invoice total is 42 pounds."
      assert_empty @server.fetched
    end
  end

  test "a personal mailbox is copied into storage that belongs to the same person" do
    Tenant.switch(@tenant) do
      @mailbox.update!(owner_subject: "ana")
      Resource::Database.create!(key: "ana-shelf", name: "Ana's shelf", owner_subject: "ana")
      Resource::Database.create!(key: "ben-shelf", name: "Ben's shelf", owner_subject: "ben")
    end
    sync(@mailbox)

    KeepMailJob.perform_now

    Tenant.switch(@tenant) do
      feed = Feed.files.sole
      assert_equal %w[ana-shelf], feed.references.where.not(resource: @mailbox).map { |held| held.resource.key }
      assert_equal [ "ana" ], feed.reload.readers
    end
  end

  test "an email stays owed while no storage takes it" do
    Tenant.switch(@tenant) { @shelf.update!(archived_at: Time.current) }
    sync(@mailbox)

    before = @server.logins

    KeepMailJob.perform_now

    Tenant.switch(@tenant) do
      assert_equal 1, MailCopy.owed.count
      assert_equal 1, Feed.files.sole.references.count
    end
    assert_equal before, @server.logins
  end

  test "a personal mailbox with only shared storage gets storage of its own, which only its person reads" do
    Tenant.switch(@tenant) { @mailbox.update!(owner_subject: "ana") }
    sync(@mailbox)

    2.times { KeepMailJob.perform_now }

    Tenant.switch(@tenant) do
      shelf = Resource::Database.where(owner_subject: "ana").sole
      feed = Feed.files.sole

      assert_equal "Kept mail", shelf.name
      assert_equal [ "ana" ], shelf.readers
      assert_equal [ shelf.id ], feed.references.where.not(resource: @mailbox).pluck(:resource_id)
      assert_equal [ "ana" ], feed.reload.readers
      assert_equal 0, MailCopy.owed.count
      assert_equal 0, @shelf.blobs.count
    end
  end

  test "one run signs in to a mailbox once, however many emails it copies" do
    4.times { |count| @server.deliver subject: "Letter #{count}", body: "Letter number #{count}." }
    sync(@mailbox)
    before = @server.logins

    KeepMailJob.perform_now

    Tenant.switch(@tenant) { assert_equal 0, MailCopy.owed.count }
    assert_equal before + 1, @server.logins
  end

  private

    def mailbox(key)
      Resource::Imap.create!(
        key: key, name: "Mail",
        details: { "host" => @server.host, "port" => @server.port, "ssl" => false },
        credentials: { "username" => "someone", "password" => "irrelevant" }
      )
    end

    def sync(resource)
      Tenant.switch(@tenant) { SyncResourceJob.perform_now(@tenant.id, resource.id) }
    end
end
