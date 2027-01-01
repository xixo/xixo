require "test_helper"

class ClosingTest < ActionDispatch::IntegrationTest
  CLOSE = "mutation($confirm: String!) { closeTenant(input: { confirm: $confirm }) { closed } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "close-#{SecureRandom.hex(4)}", name: "Closing")
    @other = Tenant.create!(subdomain: "close-#{SecureRandom.hex(4)}", name: "Staying")

    [ @tenant, @other ].each do |held|
      connect!(held)
      Tenant.switch(held) do
        Resource.declare!("hosted" => {
          "type" => "s3", "locked" => true, "default_storage" => true,
          "settings" => { "endpoint" => FakeS3::ENDPOINT, "prefix" => "%{tenant}/", "access_key_id" => "k", "secret_access_key" => "s" }
        })
        Placement.new(Intake.write!(path: "notes/kept.txt", body: "from #{held.subdomain}").feed).settled!
        Intake.write!(path: "notes/waiting.txt", body: "waits in #{held.subdomain}")
      end
    end
  end

  test "a wrong name, a token without the administrator scope, and a declared tenant are all refused" do
    assert_match(/type #{@tenant.subdomain}/, execute(CLOSE, variables: { confirm: "something" })["errors"].to_s)
    assert_match(/only an administrator/, execute(CLOSE, variables: { confirm: @tenant.subdomain }, scopes: Grant::SIGN_IN)["errors"].to_s)

    declared = Tenant.method(:declared)
    Tenant.define_singleton_method(:declared) { [ subdomain_held ] }
    Tenant.define_singleton_method(:subdomain_held) { @held_for_test }
    Tenant.instance_variable_set(:@held_for_test, @tenant.subdomain)

    assert_match(/declared by this server/, execute(CLOSE, variables: { confirm: @tenant.subdomain })["errors"].to_s)
    assert_nil @tenant.reload.closing_at
  ensure
    Tenant.define_singleton_method(:declared, declared)
  end

  test "a closed tenant stops answering at once, and its jobs are dropped" do
    assert_equal({ "closed" => true }, execute(CLOSE, variables: { confirm: @tenant.subdomain }).dig("data", "closeTenant"))
    assert_predicate @tenant.reload.closing_at, :present?

    post "/graphql", params: { query: "{ administrator }" }, headers: host_for(@tenant).merge(bearer(@tenant))

    assert_response :not_found
    assert_raises(Tenant::Refused) { Tenant.found!(@tenant.subdomain) }

    seen = []
    Tenant.every { |held| seen << held.id }

    assert_not_includes seen, @tenant.id
    assert_includes seen, @other.id
  end

  test "erasing takes its rows, its stored files, and its search entries, and leaves the other tenant whole" do
    store = Tenant.switch(@tenant) { Resource.find_by!(key: "hosted") }
    bucket = FakeS3.for(FakeS3::ENDPOINT)

    assert_equal [ "#{@tenant.subdomain}/notes/kept.txt" ], keys(bucket, @tenant)

    assert_raises(Tenant::Refused) { Tenant::Erasure.new(@tenant).run! }

    @tenant.close!
    perform_enqueued_jobs(only: EraseTenantJob)

    assert_nil Tenant.find_by(id: @tenant.id)
    assert_empty keys(bucket, @tenant)
    assert_equal [ "#{@other.subdomain}/notes/kept.txt" ], keys(bucket, @other)
    assert_equal 0, ActiveRecord::Base.connection.select_value("SELECT count(*) FROM resources WHERE id = #{store.id}")

    Tenant.switch(@other) do
      assert_equal 2, Feed.where(type: Feed::FILE).count
      assert_predicate Resource.find_by!(key: "hosted"), :present?
      assert_equal 1, ActiveStorage::Blob.count
    end
  end

  test "the sweep finishes a tenant whose first job never ran" do
    @tenant.update!(closing_at: 1.hour.ago)

    EraseTenantJob.perform_now

    assert_nil Tenant.find_by(id: @tenant.id)
    assert_predicate Tenant.find_by(id: @other.id), :present?
  end

  private

    def keys(bucket, tenant)
      bucket.list_objects_v2(bucket: "hosted", prefix: "#{tenant.subdomain}/").contents.map(&:key)
    end

    def host_for(tenant)
      { "HOST" => "#{tenant.subdomain}.xixo.test" }
    end

    def bearer(tenant, scopes: Grant::SCOPES)
      token = issuer.mint(subdomain: tenant.subdomain, scopes: scopes, audience: "http://#{tenant.subdomain}.xixo.test/mcp")

      { "Authorization" => "Bearer #{token}" }
    end

    def execute(query, variables: nil, scopes: Grant::SCOPES)
      post "/graphql", params: { query: query, variables: variables&.to_json }.compact,
                       headers: host_for(@tenant).merge(bearer(@tenant, scopes: scopes))

      response.parsed_body
    end
end
