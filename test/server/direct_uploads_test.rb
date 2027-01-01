require "test_helper"

class DirectUploadsTest < ActionDispatch::IntegrationTest
  setup do
    SearchIndex.reset!

    @tenant = Tenant.create!(subdomain: "direct-#{SecureRandom.hex(4)}", name: "Direct")
    @other = Tenant.create!(subdomain: "direct-#{SecureRandom.hex(4)}", name: "Elsewhere")

    Tenant.switch(@tenant) { @store = bucket(direct: true) }

    connect!(@tenant)
    connect!(@other)
  end

  test "starting answers with a signed address in the default storage and holds no file yet" do
    start "march.txt", "contents of march"

    assert_response :created

    body = response.parsed_body
    address = URI(body["url"])

    assert body["direct"]
    assert_equal "PUT", body["method"]
    assert_equal "s3.fake", address.host
    assert_equal "/#{@store.key}/files/march.txt", address.path
    assert_includes address.query, "X-Amz-SignedHeaders=content-length%3Bcontent-type%3Bhost%3Bx-amz-checksum-sha256"
    assert_equal "text/plain", body["headers"]["content-type"]
    assert_equal [ Digest::SHA256.digest("contents of march") ].pack("m0"), body["headers"]["x-amz-checksum-sha256"]

    Tenant.switch(@tenant) do
      assert_equal 1, DirectUpload.count
      assert_equal 0, Feed.files.count
    end
  end

  test "finishing records the file where it landed and starts its analysis" do
    start "march.txt", "contents of march"
    arrive "contents of march"

    assert_enqueued_jobs 1, only: AnalyzeFeedJob do
      finish
    end

    assert_response :accepted

    body = response.parsed_body

    assert_equal "march.txt", body["path"]
    assert_equal "text/plain", body["mime"]

    Tenant.switch(@tenant) do
      feed = Feed.find(body["feed_id"])
      held = feed.references.originals.sole

      assert_not feed.staged?
      assert_equal @store, held.resource
      assert_equal "files/march.txt", held.locator_key
      assert_equal 17, held.size
      assert_equal Digest::SHA256.hexdigest("contents of march"), held.digest
      assert_equal "upload", Analysis.find(body["analysis_id"]).step_result("placement")["by"]
      assert_equal 0, DirectUpload.count
    end
  end

  test "finishing before the bytes arrive is refused and keeps the upload open" do
    start "march.txt", "contents of march"
    finish

    assert_response :unprocessable_entity
    assert_match(/nothing arrived/, response.parsed_body["error"])
    Tenant.switch(@tenant) { assert_equal 1, DirectUpload.count }
  end

  test "bytes of another size are refused, removed from the bucket, and the upload is closed" do
    start "march.txt", "contents of march"
    arrive "something much longer than what was promised"
    finish

    assert_response :unprocessable_entity
    assert_match(/were promised/, response.parsed_body["error"])

    Tenant.switch(@tenant) do
      assert_equal 0, DirectUpload.count
      assert_equal 0, Feed.files.count
      assert_nil @store.arrived("files/march.txt")
    end
  end

  test "an upload that is still open counts against the storage limit" do
    Tenant.switch(@tenant) { limit!(@store, 20) }

    start "one.txt", "contents of march"
    assert_response :created

    start "two.txt", "contents of april"

    assert_response :unprocessable_entity
    assert_match(/is full/, response.parsed_body["error"])
  end

  test "a file the catalog already holds is answered as a duplicate and nothing opens" do
    start "march.txt", "contents of march"
    arrive "contents of march"
    finish

    start "again.txt", "contents of march"

    assert_response :ok
    assert response.parsed_body["duplicate"]
    assert_equal "#{@store.key}/files/march.txt", response.parsed_body["twin"]
    Tenant.switch(@tenant) { assert_equal 0, DirectUpload.count }
  end

  test "two open uploads at one path land at two keys" do
    start "march.txt", "first"
    first = response.parsed_body["url"]

    start "march.txt", "second, and different"

    assert_not_equal URI(first).path, URI(response.parsed_body["url"]).path
  end

  test "storage that is not direct answers that the ordinary upload is the way" do
    Tenant.switch(@tenant) do
      @store.update!(details: @store.details.merge("direct" => false))
    end

    start "march.txt", "contents of march"

    assert_response :ok
    assert_equal false, response.parsed_body["direct"]
    Tenant.switch(@tenant) { assert_equal 0, DirectUpload.count }
  end

  test "an upload is finished only by whoever started it, in the tenant it started in" do
    start "march.txt", "contents of march"
    arrive "contents of march"
    token = response.parsed_body["id"]

    post "/uploads/direct/#{token}", headers: host_for(@other).merge(bearer(@other, Grant::SCOPES))
    assert_response :not_found

    post "/uploads/direct/#{token}", headers: host_for(@tenant).merge(bearer(@tenant, Grant::SCOPES, subject: "someone-else"))
    assert_response :not_found

    Tenant.switch(@tenant) { assert_equal 1, DirectUpload.count }
  end

  test "starting needs the scope that writes the catalog" do
    start "march.txt", "contents of march", scopes: %w[xixo:catalog:read]

    assert_response :unauthorized
    assert_match(/xixo:catalog:write/, response.parsed_body["error_description"])
  end

  test "a lapsed upload is swept with the bytes it left behind" do
    start "march.txt", "contents of march"
    arrive "contents of march"

    Tenant.switch(@tenant) { DirectUpload.update_all(expires_at: 1.minute.ago) }

    finish
    assert_response :not_found

    SweepDirectUploadsJob.perform_now

    Tenant.switch(@tenant) do
      assert_equal 0, DirectUpload.count
      assert_nil @store.arrived("files/march.txt")
    end
  end

  test "the sweep leaves a file the catalog holds at the same key" do
    start "march.txt", "contents of march"
    arrive "contents of march"
    finish

    start "march.txt", "a newer march"
    Tenant.switch(@tenant) { DirectUpload.update_all(expires_at: 1.minute.ago) }

    SweepDirectUploadsJob.perform_now

    Tenant.switch(@tenant) do
      assert_equal 0, DirectUpload.count
      assert_not_nil @store.arrived("files/march.txt")
    end
  end

  private

    def bucket(direct:)
      key = "direct-#{SecureRandom.hex(4)}"
      FakeS3.store.create_bucket(bucket: key)

      Resource::S3.create!(
        key: key, name: "Files",
        details: { "endpoint" => FakeS3::ENDPOINT, "prefix" => "files/", "direct" => direct },
        credentials: { "access_key_id" => "k", "secret_access_key" => "s" }
      ).tap(&:make_default_storage!)
    end

    def limit!(store, bytes)
      store.declaring = true
      store.update!(byte_limit: bytes)
      store.declaring = false
    end

    def start(name, contents, scopes: Grant::SCOPES)
      post "/uploads/direct",
           params: { path: name, size: contents.bytesize, sha256: Digest::SHA256.hexdigest(contents) },
           headers: host_for(@tenant).merge(bearer(@tenant, scopes))

      @opened = response.parsed_body if response.status == 201
    end

    def arrive(contents)
      FakeS3.store.put_object(bucket: @store.key, key: URI(@opened["url"]).path.delete_prefix("/#{@store.key}/"), body: contents)
    end

    def finish
      post "/uploads/direct/#{@opened['id']}", headers: host_for(@tenant).merge(bearer(@tenant, Grant::SCOPES))
    end

    def host_for(tenant)
      { "HOST" => "#{tenant.subdomain}.xixo.test" }
    end

    def bearer(tenant, scopes, subject: "test")
      token = issuer.mint(subdomain: tenant.subdomain, scopes: scopes, subject: subject, audience: "http://#{tenant.subdomain}.xixo.test/mcp")

      { "Authorization" => "Bearer #{token}" }
    end
end
