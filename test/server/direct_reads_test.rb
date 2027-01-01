require "test_helper"

class DirectReadsTest < ActionDispatch::IntegrationTest
  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "reads-#{SecureRandom.hex(4)}", name: "Reads")

    Tenant.switch(@tenant) { @store = bucket(direct: true) }

    connect!(@tenant)
  end

  test "a browser session is sent to the bucket for a file it may read" do
    path = held("march.txt", "contents of march", "text/plain")
    sign_in

    get path, headers: host

    assert_response :redirect

    address = URI(response.location)
    asked = Rack::Utils.parse_query(address.query)

    assert_equal "s3.fake", address.host
    assert_equal "/#{@store.key}/files/march.txt", address.path
    assert_equal "21600", asked["X-Amz-Expires"]
    assert_equal "text/plain", asked["response-content-type"]
    assert_match(/\Ainline; filename="march.txt"/, asked["response-content-disposition"])
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "a page someone kept is still handed over as a download" do
    path = held("page.html", "<script>fetch('/graphql')</script>", "text/html")
    sign_in

    get path, headers: host

    assert_match(/\Aattachment;/, Rack::Utils.parse_query(URI(response.location).query)["response-content-disposition"])
  end

  test "a request that carries a token is answered with the bytes" do
    get held("march.txt", "contents of march", "text/plain"), headers: host.merge(bearer)

    assert_response :success
    assert_equal "contents of march", response.body
  end

  test "a client that carries a token asks where the file is" do
    get held("march.txt", "contents of march", "text/plain").sub(/content\z/, "address"), headers: host.merge(bearer)

    assert_response :success
    assert_equal "s3.fake", URI(response.parsed_body["url"]).host
    assert_in_delta 6.hours.from_now, Time.iso8601(response.parsed_body["expires_at"]), 60
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "storage that is not direct has no address, and the browser gets the bytes" do
    Tenant.switch(@tenant) { @store.update!(details: @store.details.merge("direct" => false)) }

    path = held("march.txt", "contents of march", "text/plain")

    get path.sub(/content\z/, "address"), headers: host.merge(bearer)
    assert_response :success
    assert_nil response.parsed_body["url"]
    assert_nil response.parsed_body["expires_at"]

    sign_in
    get path, headers: host

    assert_response :success
    assert_equal "contents of march", response.body
  end

  test "nobody locates a file without the scope that reads the catalog" do
    get held("march.txt", "contents of march", "text/plain").sub(/content\z/, "address"), headers: host.merge(bearer(scopes: %w[xixo:catalog:write]))

    assert_response :unauthorized
  end

  test "the page may load pictures and media from the bucket, and only this tenant's" do
    other = Tenant.create!(subdomain: "reads-#{SecureRandom.hex(4)}", name: "Elsewhere")

    get "/auth/session", headers: host

    policy = response.headers["Content-Security-Policy"]

    assert_match(%r{img-src [^;]*http://s3\.fake}, policy)
    assert_match(%r{media-src [^;]*http://s3\.fake}, policy)

    get "/auth/session", headers: { "HOST" => "#{other.subdomain}.xixo.test" }

    assert_no_match(/s3\.fake/, response.headers["Content-Security-Policy"])
  end

  private

    def bucket(direct:)
      key = "reads-#{SecureRandom.hex(4)}"
      FakeS3.store.create_bucket(bucket: key)

      Resource::S3.create!(
        key: key, name: "Files",
        details: { "endpoint" => FakeS3::ENDPOINT, "prefix" => "files/", "direct" => direct },
        credentials: { "access_key_id" => "k", "secret_access_key" => "s" }
      )
    end

    def held(name, contents, mime)
      Tenant.switch(@tenant) do
        FakeS3.store.put_object(bucket: @store.key, key: "files/#{name}", body: contents)

        feed = Feed.create!(type: Feed::FILE, key: name, title: name)
        reference = Reference.create!(feed: feed, resource: @store, locator_key: "files/#{name}", role: Reference::ORIGINAL,
                                      locator: { "bucket" => @store.key, "key" => "files/#{name}" }, mime: mime, size: contents.bytesize)

        "/references/#{reference.id}/content"
      end
    end

    def sign_in
      get "/auth", headers: host
      granted = issuer.authorize!(response.location, scopes: Grant::SCOPES)

      get "/auth/callback", params: { code: granted[:code], state: granted[:state] }, headers: host
    end

    def host
      { "HOST" => "#{@tenant.subdomain}.xixo.test" }
    end

    def bearer(scopes: Grant::SCOPES)
      token = issuer.mint(subdomain: @tenant.subdomain, scopes: scopes, audience: "http://#{@tenant.subdomain}.xixo.test/mcp")

      { "Authorization" => "Bearer #{token}" }
    end
end
