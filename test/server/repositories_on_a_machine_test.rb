require "test_helper"
require_relative "../support/git_server"
require_relative "../support/machine_git"
require_relative "../support/machines"

class RepositoriesOnAMachineTest < ActionDispatch::IntegrationTest
  include GitServer
  include Machines

  ADMIN = (%w[xixo:resources:read xixo:resources:command] + Grant::ADMINISTRATIVE).freeze

  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "media-#{SecureRandom.hex(4)}", name: "Media")
    connect!(@tenant)
    @machine = machine_on(@tenant, key: "media")
    Tenant.switch(@tenant) { hosting!(@machine) }

    @root = Dir.mktmpdir("xixo-machine-repositories")
    @server_root = Dir.mktmpdir("xixo-repositories")
    ENV["XIXO_REPOSITORY_ROOT"] = @server_root
    MachineGit.root = @root
    MachineGit.asked = []

    @repository = Tenant.switch(@tenant) { Resource::Repository.create!(key: "photos", name: "Photos", via: @machine) }
  end

  teardown do
    MachineGit.root = nil
    ENV.delete("XIXO_REPOSITORY_ROOT")
    FileUtils.remove_entry(@root, true)
    FileUtils.remove_entry(@server_root, true)
    forget_work_trees
  end

  test "a push lands on the machine, a clone comes back from it, and the files are catalogued" do
    pushed = work_tree("README.md" => "# Photos\n", "list.txt" => "one\ntwo\n")
    admin = git_token(@tenant, scopes: ADMIN)

    perform_enqueued_jobs(only: SyncResourceJob) do
      git!("push", "--quiet", clone_url(@tenant, "photos"), "main", dir: pushed, tenant: @tenant, token: admin)
    end

    assert File.directory?(File.join(@root, "#{@repository.id}.git", "objects"))
    assert_empty Dir.children(@server_root), "nothing lands on the server"

    clone = File.join(Dir.mktmpdir("xixo-clone").tap { |dir| @work_trees << dir }, "photos")
    git!("clone", "--quiet", clone_url(@tenant, "photos"), clone, tenant: @tenant, token: admin)
    assert_equal "one\ntwo\n", File.read(File.join(clone, "list.txt"))

    Tenant.switch(@tenant) do
      assert_equal %w[README.md list.txt], Reference.where(resource_id: @repository.id).pluck(:locator_key).sort
      assert_equal "pushed to photos", AuditEvent.find_by!(channel: "git", action: "push", status: "ok").told
    end

    served = MachineGit.asked.select { |held| held["do"] == "serve" }
    assert_includes served.pluck("path"), "git-receive-pack"
    assert served.all? { |held| held["user"] == "test" }
  end

  test "its check asks the machine to make it" do
    Tenant.switch(@tenant) { assert @repository.check! }

    assert File.directory?(File.join(@root, "#{@repository.id}.git", "objects"))
    assert_equal({ "repository" => @repository.id.to_s, "do" => "init" }, MachineGit.asked.last)
  end

  test "a machine that is not connected answers that it is away" do
    Tenant.switch(@tenant) { @machine.update!(details: @machine.details.deep_merge("machine" => { "connected" => false })) }

    _out, err, status = git("ls-remote", clone_url(@tenant, "photos"), tenant: @tenant, token: git_token(@tenant, scopes: ADMIN))

    assert_not status.success?
    assert_match(/503/, err)
  end

  test "a repository lives on a machine whose xixo link runs git, and stays there" do
    Tenant.switch(@tenant) do
      plain = machine_on(@tenant, key: "laptop")
      refused = Resource::Repository.new(key: "notes", via: plain)
      assert_not refused.valid?
      assert_match(/runs git/, refused.errors[:via].join(" "))

      other = machine_on(@tenant, key: "attic")
      hosting!(other)
      @repository.via = other
      assert_not @repository.valid?
      assert_match(/stays on the machine/, @repository.errors[:via].join(" "))
    end
  end

  test "deleting the repository asks the machine to remove it" do
    pushed = work_tree("README.md" => "# Photos\n")
    perform_enqueued_jobs(only: SyncResourceJob) do
      git!("push", "--quiet", clone_url(@tenant, "photos"), "main", dir: pushed, tenant: @tenant,
                                                                     token: git_token(@tenant, scopes: ADMIN))
    end

    Tenant.switch(@tenant) do
      @repository.update!(archived_at: Time.current)
    end
    perform_enqueued_jobs(only: RemoveRepositoriesJob) { Tenant.switch(@tenant) { @repository.delete! } }

    Tenant.switch(@tenant) do
      assert_empty @machine.reload.owed_removals
      assert_equal "media removed the repository photos", AuditEvent.find_by!(action: "repository_removed", status: "ok").told
    end

    assert_not File.exist?(File.join(@root, "#{@repository.id}.git"))
    assert_equal({ "repository" => @repository.id.to_s, "do" => "delete" }, MachineGit.asked.last)
  end

  test "a machine that is away when its repository is deleted removes it when it next connects" do
    Tenant.switch(@tenant) { @repository.check! }
    folder = File.join(@root, "#{@repository.id}.git")

    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.deep_merge("machine" => { "connected" => false }))
      @repository.update!(archived_at: Time.current)
    end
    perform_enqueued_jobs(only: RemoveRepositoriesJob) { Tenant.switch(@tenant) { @repository.delete! } }

    Tenant.switch(@tenant) do
      assert File.directory?(folder)
      assert_equal({ @repository.id.to_s => "photos" }, @machine.reload.owed_removals)
      assert_not AuditEvent.exists?(action: "repository_removed")
    end
    perform_enqueued_jobs(only: RemoveRepositoriesJob) do
      Tenant.switch(@tenant) { @machine.greeted!({ "folders" => [ "/srv/media" ], "git" => true }, session: "s2") }
    end

    Tenant.switch(@tenant) do
      assert_empty @machine.reload.owed_removals
      assert AuditEvent.exists?(action: "repository_removed", status: "ok")
    end

    assert_not File.exist?(folder)
  end

  test "a machine that refuses the removal is asked again when it next connects" do
    Tenant.switch(@tenant) do
      @machine.remove_repository!(@repository)
      @machine.reload.define_singleton_method(:git) { |*| raise Resource::Machine::Refusal, "media: xixo link said the folder is busy" }
      @machine.settle_removals!

      assert_equal({ @repository.id.to_s => "photos" }, @machine.reload.owed_removals)
      assert_match(/did not remove the repository photos, and xixo asks again/,
                   AuditEvent.find_by!(action: "repository_removed", status: "error").told)
    end
  end

  private

    def hosting!(machine)
      machine.update!(details: machine.details.deep_merge("machine" => { "git" => true }))
    end
end
