require "test_helper"
require_relative "../support/git_server"

class HostedRepositoriesTest < ActionDispatch::IntegrationTest
  include GitServer

  READ = %w[xixo:resources:read].freeze
  PUSH = %w[xixo:resources:read xixo:resources:command].freeze
  ADMIN = (PUSH + Grant::ADMINISTRATIVE).freeze

  setup do
    SearchIndex.reset!

    @root = Dir.mktmpdir("xixo-repositories")
    ENV["XIXO_REPOSITORY_ROOT"] = @root

    @tenant = Tenant.create!(subdomain: "repos-#{SecureRandom.hex(4)}", name: "Repositories")
    connect!(@tenant)
    @repository = Tenant.switch(@tenant) { Resource::Repository.create!(key: "notes", name: "Notes") }
  end

  teardown do
    ENV.delete("XIXO_REPOSITORY_ROOT")
    FileUtils.remove_entry(@root, true)
    forget_work_trees
  end

  test "an administrator pushes, and someone who can read clones what was pushed" do
    pushed = work_tree("README.md" => "# Notes\n", "lib/note.rb" => "class Note\nend\n")

    git!("push", "--quiet", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant,
                                                                  token: git_token(@tenant, scopes: ADMIN))

    clone = File.join(Dir.mktmpdir("xixo-clone").tap { |dir| @work_trees << dir }, "notes")
    git!("clone", "--quiet", clone_url(@tenant, "notes"), clone, tenant: @tenant, token: git_token(@tenant, scopes: READ))

    assert_equal "# Notes\n", File.read(File.join(clone, "README.md"))
    assert_equal "class Note\nend\n", File.read(File.join(clone, "lib/note.rb"))
  end

  test "a push is catalogued and shows in Activity" do
    pushed = work_tree("README.md" => "# Notes\n", "lib/note.rb" => "class Note\nend\n")

    perform_enqueued_jobs(only: SyncResourceJob) do
      git!("push", "--quiet", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant,
                                                                    token: git_token(@tenant, scopes: ADMIN))
    end

    Tenant.switch(@tenant) do
      assert_equal %w[README.md lib/note.rb], Reference.where(resource_id: @repository.id).pluck(:locator_key).sort

      pushed_event = AuditEvent.find_by!(channel: "git", action: "push", status: "ok")
      assert_equal "pushed to notes", pushed_event.told
      assert_equal "notes", pushed_event.arguments["repository"]
      assert Run.exists?(kind: "sync", resource_id: @repository.id)
    end
  end

  test "git is asked for a password, and the token in it is let in" do
    _out, err, status = git("ls-remote", clone_url(@tenant, "notes"), tenant: @tenant)

    assert_not status.success?
    assert_match(/Authentication failed|could not read Username|terminal prompts disabled/i, err)

    with_token = clone_url(@tenant, "notes").sub("http://", "http://xixo:#{git_token(@tenant, scopes: READ)}@")
    _out, err, status = git("ls-remote", with_token, tenant: @tenant)

    assert status.success?, err
  end

  test "a token without the command scope cannot push" do
    pushed = work_tree("README.md" => "# Notes\n")

    _out, err, status = git("push", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant,
                                                                           token: git_token(@tenant, scopes: READ))

    assert_not status.success?
    assert_match(/403/, err)
    Tenant.switch(@tenant) do
      assert_nil @repository.tip
      assert AuditEvent.exists?(channel: "git", action: "push", status: "denied")
    end
  end

  test "a member who is no administrator cannot push to a shared repository, and pushes to their own" do
    pushed = work_tree("README.md" => "# Mine\n")
    Tenant.switch(@tenant) { Resource::Repository.create!(key: "mine", owner_subject: "member") }
    member = git_token(@tenant, scopes: PUSH, subject: "member")

    _out, _err, status = git("push", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant, token: member)
    assert_not status.success?

    git!("push", "--quiet", clone_url(@tenant, "mine"), "main", dir: pushed, tenant: @tenant, token: member)

    _out, _err, status = git("ls-remote", clone_url(@tenant, "mine"), tenant: @tenant,
                                                                       token: git_token(@tenant, scopes: READ, subject: "someone"))
    assert_not status.success?, "someone else's personal repository is not there for them"
  end

  test "a repository belongs to its tenant, and another tenant's token finds nothing" do
    other = Tenant.create!(subdomain: "others-#{SecureRandom.hex(4)}", name: "Others")
    connect!(other)
    pushed = work_tree("README.md" => "# Notes\n")

    git!("push", "--quiet", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant,
                                                                  token: git_token(@tenant, scopes: ADMIN))

    _out, _err, status = git("ls-remote", clone_url(other, "notes"), tenant: other, token: git_token(other, scopes: ADMIN))
    assert_not status.success?

    _out, _err, status = git("ls-remote", clone_url(@tenant, "notes"), tenant: @tenant, token: git_token(other, scopes: ADMIN))
    assert_not status.success?, "a token from another tenant is refused"

    Tenant.switch(other) { assert_nil Resource::Repository.find_by(key: "notes") }
  end

  test "xixo's own refs are hidden from clients and refused to pushes" do
    pushed = work_tree("README.md" => "# Notes\n")
    admin = git_token(@tenant, scopes: ADMIN)

    perform_enqueued_jobs(only: SyncResourceJob) do
      git!("push", "--quiet", clone_url(@tenant, "notes"), "main", dir: pushed, tenant: @tenant, token: admin)
    end

    listed = git!("ls-remote", clone_url(@tenant, "notes"), tenant: @tenant, token: admin)
    assert_match %r{refs/heads/main}, listed
    assert_no_match %r{refs/xixo}, listed

    Tenant.switch(@tenant) do
      held = @repository.held_refs
      @repository.send(:git, "update-ref", "refs/xixo/checkpoint", "refs/heads/main")
      assert_equal held, @repository.held_refs, "a catalog sync moving xixo's own refs is no push"
    end

    _out, _err, status = git("push", clone_url(@tenant, "notes"), "main:refs/xixo/head", dir: pushed, tenant: @tenant,
                                                                                         token: admin)
    assert_not status.success?

    Tenant.switch(@tenant) do
      assert_equal 1, AuditEvent.where(channel: "git", action: "push", status: "ok").count
      refused = AuditEvent.find_by!(channel: "git", action: "push", status: "denied")
      assert_equal "was refused notes", refused.told
    end
  end

  test "the first branch pushed becomes the default when main is not there" do
    pushed = work_tree("README.md" => "# Notes\n")
    git!("branch", "-m", "main", "trunk", dir: pushed, tenant: @tenant)

    git!("push", "--quiet", clone_url(@tenant, "notes"), "trunk", dir: pushed, tenant: @tenant,
                                                                   token: git_token(@tenant, scopes: ADMIN))

    Tenant.switch(@tenant) { assert_equal "trunk", @repository.branch }
  end

  test "smart HTTP is all xixo serves, and someone with no token is asked for one" do
    get "/git/notes.git/info/refs", headers: { "HOST" => git_host(@tenant) }

    assert_response :unauthorized
    assert_match(/\ABasic realm="xixo"/, response.headers["WWW-Authenticate"])
    Tenant.switch(@tenant) { assert_not AuditEvent.exists?(channel: "git"), "git asks without a token first, every time" }

    get "/git/notes.git/info/refs", headers: { "HOST" => git_host(@tenant), "Authorization" => "Basic #{Base64.strict_encode64('xixo:nonsense')}" }
    assert_response :unauthorized
    Tenant.switch(@tenant) { assert AuditEvent.exists?(channel: "git", action: "authorize", status: "denied") }

    token = issuer.mint(subdomain: @tenant.subdomain, scopes: READ, audience: "http://#{git_host(@tenant)}/mcp")
    get "/git/notes.git/info/refs", headers: { "HOST" => git_host(@tenant), "Authorization" => "Bearer #{token}" }

    assert_response :forbidden
  end
end
