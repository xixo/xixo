require_relative "test_helper"

class FoundingTest < FoundedTest
  test "a host nobody founded is not served, and a visit to it creates nothing" do
    at "nobody"

    [ "/", "/id/login", "/id/.well-known/openid-configuration" ].each do |path|
      get path

      assert_response :not_found, path
    end

    assert_nil Tenant.find_by(subdomain: "nobody")
    assert_nil masks_tenant("nobody")
  end

  test "a founded tenant answers at its own host, with its own masks and the defaults attached" do
    tenant = Tenant.found!("demo", name: "Demo")

    at "demo"

    assert_equal "https://demo.founded.test/id", issuer
    assert_equal "Demo", masks_tenant("demo").name
    assert_predicate masks_tenant("demo").setup_token!, :present?
    assert_equal Resource::Defaults::ALL.map(&:key).sort, tenant.reload.defaults_offered.sort
  end

  test "erasing a founded tenant takes its built-in masks with it, and leaves the other tenant signing in" do
    Tenant.found!("demo")
    Tenant.found!("acme")

    closed = Tenant.find_by!(subdomain: "demo").close!
    EraseTenantJob.perform_now(closed.id)

    assert_nil Tenant.find_by(subdomain: "demo")
    assert_nil masks_tenant("demo")

    at "demo"
    get "/id/.well-known/openid-configuration"

    assert_response :not_found

    at "acme"

    assert_equal "https://acme.founded.test/id", issuer
    assert_predicate Tenant.found!("demo"), :persisted?
    assert_predicate masks_tenant("demo"), :present?
  end

  test "two founded tenants share no issuer, no signing key, and no setup token" do
    Tenant.found!("demo")
    Tenant.found!("acme")

    issuers = %w[demo acme].map { |name| at(name) && issuer }
    keys = %w[demo acme].map { |name| masks_tenant(name).signing_key.kid }
    tokens = %w[demo acme].map { |name| masks_tenant(name).setup_token! }

    assert_equal [ "https://demo.founded.test/id", "https://acme.founded.test/id" ], issuers
    assert_equal 2, keys.uniq.size
    assert_equal 2, tokens.uniq.size
  end

  test "a setup token of one tenant sets up nobody at another" do
    Tenant.found!("demo")
    Tenant.found!("acme")

    at "acme"
    post "/id/login", params: { event: "signup", token: masks_tenant("demo").setup_token!, nickname: "owner",
                                email: "owner@example.invalid", password: "a-long-enough-password",
                                password_confirmation: "a-long-enough-password" }, as: :json

    assert_equal 0, Masks::Server::Tenancy.switch(masks_tenant("acme")) { Masks::Server::Actor.count }
  end

  test "founding a tenant twice finds the one that exists" do
    first = Tenant.found!("demo")

    assert_equal first, Tenant.found!("demo")
    assert_equal 1, Tenant.where(subdomain: "demo").count
    assert_equal 1, Masks::Server::Tenant.where(subdomain: "demo").count
  end

  test "a reserved name, and the name the bare domain would resolve to, are refused" do
    %w[docs www id api founded].each do |name|
      assert_raises(ActiveRecord::RecordInvalid, name) { Tenant.found!(name) }
      assert_nil masks_tenant(name), name
    end
  end

  test "a host that only starts with a tenant's name is not that tenant" do
    Tenant.found!("demo")

    [ "demo.elsewhere.test", "demo.deeper.founded.test" ].each do |elsewhere|
      host! elsewhere

      [ "/", "/id/.well-known/openid-configuration" ].each do |path|
        get path

        assert_response :not_found, "#{elsewhere}#{path}"
      end
    end

    at "demo"
    get "/"

    assert_not_equal 404, response.status
  end
end
