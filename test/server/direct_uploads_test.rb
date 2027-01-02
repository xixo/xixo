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

  test "a large file from a client that sends parts opens in parts, and each part has its own signed address" do
    begin_parts

    assert_response :created
    assert_equal({ "count" => 3, "size" => 6 }, @opened["parts"])
    assert_nil @opened["url"]

    post "/uploads/direct/#{@opened['id']}/parts/3", headers: signed_in

    assert_response :ok

    address = URI(response.parsed_body["url"])

    assert_equal "PUT", response.parsed_body["method"]
    assert_equal "/#{@store.key}/files/film.bin", address.path
    assert_includes address.query, "partNumber=3"
    assert_includes address.query, "X-Amz-SignedHeaders=content-length%3Bhost"
  end

  test "a part outside the upload is refused" do
    begin_parts

    [ 0, 4, "x" ].each do |number|
      post "/uploads/direct/#{@opened['id']}/parts/#{number}", headers: signed_in

      assert_response :unprocessable_entity
    end
  end

  test "a client that does not say it sends parts gets one address, however large the file" do
    start "film.bin", FILM

    assert_response :created
    assert_nil @opened["parts"]
    assert @opened["url"]
  end

  test "finishing joins the parts into one file and records it" do
    begin_parts
    send_parts 1, 2, 3

    assert_enqueued_jobs 1, only: AnalyzeFeedJob do
      finish
    end

    assert_response :accepted

    Tenant.switch(@tenant) do
      held = Feed.find(response.parsed_body["feed_id"]).references.originals.sole

      assert_equal "files/film.bin", held.locator_key
      assert_equal FILM.bytesize, held.size
      assert_nil held.digest
      assert_equal FILM, FakeS3.store.get_object(bucket: @store.key, key: "files/film.bin").body.read
      assert_equal 0, DirectUpload.count
      assert_empty FakeS3.store.open_uploads
    end
  end

  test "finishing while a part is missing is refused and keeps the upload open" do
    begin_parts
    send_parts 1, 3
    finish

    assert_response :unprocessable_entity
    assert_match(/1 of 3 parts/, response.parsed_body["error"])
    Tenant.switch(@tenant) { assert_equal 1, DirectUpload.count }

    send_parts 2
    finish

    assert_response :accepted
  end

  test "a part of another size closes the upload and leaves nothing in the bucket" do
    begin_parts
    send_parts 1, 2
    FakeS3.store.upload_part(bucket: @store.key, key: "files/film.bin", upload_id: upload_id, part_number: 3, body: "far too many bytes")
    finish

    assert_response :unprocessable_entity
    assert_match(/another size/, response.parsed_body["error"])

    Tenant.switch(@tenant) do
      assert_equal 0, DirectUpload.count
      assert_equal 0, Feed.files.count
      assert_nil @store.arrived("files/film.bin")
      assert_empty FakeS3.store.open_uploads
    end
  end

  test "an upload in parts counts against the storage limit from the start" do
    Tenant.switch(@tenant) { limit!(@store, 20) }

    begin_parts
    assert_response :created

    start "two.txt", "contents"

    assert_response :unprocessable_entity
    assert_match(/is full/, response.parsed_body["error"])
  end

  test "giving up an upload frees its room and removes its parts" do
    Tenant.switch(@tenant) { limit!(@store, 20) }

    begin_parts
    send_parts 1

    delete "/uploads/direct/#{@opened['id']}", headers: signed_in

    assert_response :no_content
    assert_empty FakeS3.store.open_uploads
    Tenant.switch(@tenant) { assert_equal 0, DirectUpload.count }

    start "two.txt", "contents"

    assert_response :created
  end

  test "giving up an upload with one address keeps its room, because the address still works" do
    Tenant.switch(@tenant) { limit!(@store, 20) }

    start "march.txt", "contents of march"

    delete "/uploads/direct/#{@opened['id']}", headers: signed_in

    assert_response :no_content
    Tenant.switch(@tenant) { assert_equal 1, DirectUpload.count }

    start "two.txt", "contents of april"

    assert_response :unprocessable_entity
    assert_match(/is full/, response.parsed_body["error"])
  end

  test "asking for a part keeps an upload open while it is still sending, up to a week" do
    begin_parts

    Tenant.switch(@tenant) { DirectUpload.update_all(expires_at: 10.minutes.from_now) }

    post "/uploads/direct/#{@opened['id']}/parts/1", headers: signed_in

    assert_response :ok
    Tenant.switch(@tenant) { assert_in_delta DirectUpload::LIFETIME.from_now, DirectUpload.sole.expires_at, 60 }

    Tenant.switch(@tenant) { DirectUpload.update_all(created_at: 8.days.ago, expires_at: 10.minutes.from_now) }

    post "/uploads/direct/#{@opened['id']}/parts/2", headers: signed_in

    assert_response :ok
    Tenant.switch(@tenant) { assert_operator DirectUpload.sole.expires_at, :<, 11.minutes.from_now }
  end

  test "a file that comes with its SHA-256 and fits one address is not cut into parts" do
    begin_parts sha256: Digest::SHA256.hexdigest(FILM)

    assert_response :created
    assert_nil @opened["parts"]
    assert_equal [ Digest::SHA256.digest(FILM) ].pack("m0"), @opened["headers"]["x-amz-checksum-sha256"]
  end

  test "only whoever started an upload gets its parts or gives it up" do
    begin_parts

    post "/uploads/direct/#{@opened['id']}/parts/1", headers: host_for(@tenant).merge(bearer(@tenant, Grant::SCOPES, subject: "someone-else"))
    assert_response :not_found

    delete "/uploads/direct/#{@opened['id']}", headers: host_for(@other).merge(bearer(@other, Grant::SCOPES))
    assert_response :not_found

    Tenant.switch(@tenant) { assert_equal 1, DirectUpload.count }
  end

  test "a lapsed upload in parts is swept with its parts" do
    begin_parts
    send_parts 1, 2

    Tenant.switch(@tenant) { DirectUpload.update_all(expires_at: 1.minute.ago) }

    SweepDirectUploadsJob.perform_now

    Tenant.switch(@tenant) { assert_equal 0, DirectUpload.count }
    assert_empty FakeS3.store.open_uploads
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

    FILM = "seventeen bytes!!".freeze

    def begin_parts(**more)
      Resource::S3.send(:remove_const, :PART)
      Resource::S3.const_set(:PART, 6)

      post "/uploads/direct", params: { path: "film.bin", size: FILM.bytesize, parts: true, **more }, headers: signed_in

      @opened = response.parsed_body if response.status == 201
    ensure
      Resource::S3.send(:remove_const, :PART)
      Resource::S3.const_set(:PART, 64.megabytes)
    end

    def upload_id
      Tenant.switch(@tenant) { DirectUpload.sole.upload_id }
    end

    def send_parts(*numbers)
      id = upload_id

      numbers.each do |number|
        FakeS3.store.upload_part(bucket: @store.key, key: "files/film.bin", upload_id: id, part_number: number,
                                 body: FILM.byteslice((number - 1) * 6, 6))
      end
    end

    def signed_in
      host_for(@tenant).merge(bearer(@tenant, Grant::SCOPES))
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
