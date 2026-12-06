require "test_helper"

class RepositoryResourceTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir("xixo-repositories")
    ENV["XIXO_REPOSITORY_ROOT"] = @root
    @tenant = Tenant.create!(subdomain: "repo-#{SecureRandom.hex(4)}", name: "Repo")
  end

  teardown do
    ENV.delete("XIXO_REPOSITORY_ROOT")
    FileUtils.remove_entry(@root, true)
  end

  test "a repository lives under the root, in its tenant's folder, named for its id" do
    Tenant.switch(@tenant) do
      repository = Resource::Repository.create!(key: "notes")

      assert_equal File.join(@root, @tenant.id.to_s, "#{repository.id}.git"), repository.working_dir

      repository.check!
      assert File.directory?(File.join(repository.working_dir, "objects"))
      assert_equal "main", repository.branch
    end
  end

  test "the root is the storage folder unless XIXO_REPOSITORY_ROOT moves it" do
    ENV.delete("XIXO_REPOSITORY_ROOT")

    assert_equal Rails.root.join("storage/repositories").to_s, Resource::Repository.root
  end

  test "the name is the address, so only a plain name is a repository" do
    Tenant.switch(@tenant) do
      %w[notes my-notes notes.v2 a].each do |named|
        assert Resource::Repository.new(key: named).valid?, "#{named} is a name"
      end

      [ "Notes", "../notes", "notes.git", "notes/more", "-notes", "no..tes", "notes.", "" ].each do |named|
        assert_not Resource::Repository.new(key: named).valid?, "#{named.inspect} is no name"
      end
    end
  end

  test "deleting a repository deletes its folder" do
    Tenant.switch(@tenant) do
      repository = Resource::Repository.create!(key: "gone")
      repository.check!
      held = repository.working_dir

      repository.put_away
      repository.delete!

      assert_not File.exist?(held)
    end
  end

  test "an empty repository syncs nothing and does not fail" do
    Tenant.switch(@tenant) do
      repository = Resource::Repository.create!(key: "empty")
      pages = []

      repository.each_page { |batch, _| pages << batch }

      assert_empty pages
    end
  end
end
