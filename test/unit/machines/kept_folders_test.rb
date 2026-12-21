require "test_helper"
require_relative "../../support/machines"

class KeptFoldersTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Machines

  KEPT = "/Users/alice/Library/Application Support/xixo-link/kept/Messages".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "kept-#{SecureRandom.hex(4)}", name: "Kept")
    @machine = machine_on(@tenant, folders: [ "/srv/media", KEPT ])
  end

  def said(kept)
    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.deep_merge("machine" => { "kept" => kept }))
      @machine.catalog_shared!
      Resource::Filesystem.where(via_id: @machine.id).order(:id).to_a
    end
  end

  test "a hello keeps only the kept folders it also shares" do
    held = Resource::Machine::Hello.from("folders" => [ "/srv/media", KEPT ], "kept" => [ KEPT, "/etc" ])

    assert_equal [ KEPT ], held["kept"]
    assert_empty Resource::Machine::Hello.from("folders" => [ "/srv/media" ])["kept"]
  end

  test "a kept folder belongs to the one person who operates the machine, and nobody else reads it" do
    media, messages = said([ KEPT ])

    assert media.for_operators?
    assert_nil media.owner_subject

    assert_equal "alice", messages.owner_subject
    assert_not messages.for_operators?
    assert messages.personal?
    assert_equal [ "alice" ], messages.readers

    Tenant.switch(@tenant) do
      assert_includes Resource.where(owner_subject: "alice"), messages
      assert_not_includes Resource.shared, messages
    end
  end

  test "a machine with two operators keeps the folder for no one" do
    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.deep_merge("operators" => %w[alice bob], "machine" => { "kept" => [ KEPT ] }))
    end

    assert_equal [ "/srv/media" ], said([ KEPT ]).map(&:folder)
  end

  test "a kept folder is put away when its person stops being the one operator, and never passes to another" do
    said([ KEPT ])

    Tenant.switch(@tenant) { @machine.update!(details: @machine.details.merge("operators" => [ "bob" ])) }
    held = said([ KEPT ]).select { |folder| folder.folder == KEPT }

    assert_equal [ "alice" ], held.map(&:owner_subject)
    assert held.first.archived_at.present?

    Tenant.switch(@tenant) { @machine.update!(details: @machine.details.merge("operators" => [ "alice" ])) }
    back = said([ KEPT ]).select { |folder| folder.folder == KEPT }

    assert_equal [ "alice" ], back.map(&:owner_subject)
    assert_nil back.first.archived_at
  end

  test "a kept folder is put away when the machine stops keeping it" do
    said([ KEPT ])

    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.deep_merge("machine" => { "folders" => [ "/srv/media" ], "kept" => [] }))
      @machine.catalog_shared!

      assert Resource::Filesystem.find_by!(via_id: @machine.id, owner_subject: "alice").archived_at.present?
    end
  end
end
