require "test_helper"
require_relative "../support/machines"

class LinkUploadsTest < ActionDispatch::IntegrationTest
  include Machines

  setup do
    @tenant = Tenant.create!(subdomain: "uploads-#{SecureRandom.hex(4)}", name: "Uploads")
    connect!(@tenant)
    @machine = machine_on(@tenant, client_id: "box-client")
    @other = machine_on(@tenant, key: "other", client_id: "other-client")
    @body = SecureRandom.random_bytes(Resource::Machine::MOST_CHUNKED + 100)
    @staged = Tenant.switch(@tenant) { Resource::Machine.find(@machine.id).upload(StringIO.new(@body)) }
  end

  test "the machine an upload was staged for fetches it once with a proof for its address" do
    fetch(client_id: "box-client")

    assert_response :ok
    assert_equal @body, response.body.b
    assert_equal "no-store", response.headers["Cache-Control"]

    fetch(client_id: "box-client")
    assert_response :not_found
  end

  test "another machine cannot fetch it" do
    fetch(client_id: "other-client")

    assert_response :not_found
    fetch(client_id: "box-client")
    assert_response :ok
  end

  test "a token without a proof, or a proof for another address, is refused" do
    token = machine_token(@tenant, client_id: "box-client")

    get path, headers: { "HOST" => host, "Authorization" => "DPoP #{token}" }
    assert_response :unauthorized

    get path, headers: { "HOST" => host, "Authorization" => "DPoP #{token}",
                         "DPoP" => dpop_proof(token, url: "http://#{host}/link/uploads/#{SecureRandom.uuid}") }
    assert_response :unauthorized
  end

  test "an upload nobody fetched in time is gone" do
    travel LinkExchange::FETCHED_WITHIN + 1.minute do
      fetch(client_id: "box-client")
    end

    assert_response :not_found
  end

  test "a relayed upload is served part by part to its machine, as the bytes arrive" do
    first = SecureRandom.random_bytes(Resource::Machine::MOST_CHUNKED)
    second = SecureRandom.random_bytes(1000)
    relayed = Tenant.switch(@tenant) { Resource::Machine.find(@machine.id).relayed_upload(first.bytesize + second.bytesize) }

    part(relayed, 0, client_id: "box-client")
    assert_response :no_content

    Tenant.switch(@tenant) { relayed.chunks.create!(seq: 0, bytes: first) }
    part(relayed, 0, client_id: "other-client")
    assert_response :not_found

    part(relayed, 0, client_id: "box-client")
    assert_response :ok
    assert_equal first[0, 100], response.body.b[0, 100]

    part(relayed, 100, client_id: "box-client")
    assert_equal first.byteslice(100..), response.body.b

    Tenant.switch(@tenant) { relayed.chunks.create!(seq: 1, bytes: second) }
    part(relayed, first.bytesize, client_id: "box-client")
    assert_response :ok
    assert_equal second, response.body.b
    Tenant.switch(@tenant) { assert_equal [ 1 ], relayed.chunks.pluck(:seq) }

    part(relayed, 50, client_id: "box-client")
    assert_response :range_not_satisfiable

    part(relayed, first.bytesize + second.bytesize + 1, client_id: "box-client")
    assert_response :range_not_satisfiable
  end

  test "a relayed upload is never served whole, and a staged one never in parts" do
    relayed = Tenant.switch(@tenant) { Resource::Machine.find(@machine.id).relayed_upload(10) }

    token = machine_token(@tenant, client_id: "box-client")
    whole = "/link/uploads/#{relayed.request}"
    get whole, headers: { "HOST" => host, "Authorization" => "DPoP #{token}", "DPoP" => dpop_proof(token, url: "http://#{host}#{whole}") }
    assert_response :not_found

    get "#{path}?from=0", headers: { "HOST" => host, "Authorization" => "DPoP #{token}",
                                      "DPoP" => dpop_proof(token, url: "http://#{host}#{path}") }
    assert_response :not_found
  end

  test "an upload waits as a file on the server, not in rows, and goes once the machine has it" do
    Tenant.switch(@tenant) do
      exchange = LinkExchange.find_by(request: @staged["upload"])

      assert_equal 0, exchange.chunks.count
      assert_equal @body.bytesize, exchange.blob.byte_size
      assert_equal @body.bytesize, exchange.received
    end

    fetch(client_id: "box-client")
    assert_equal @body, response.body.b

    Tenant.switch(@tenant) { Resource::Machine.find(@machine.id).forget(@staged["upload"]) }

    Tenant.switch(@tenant) do
      assert_nil LinkExchange.find_by(request: @staged["upload"])
      assert_equal 0, ActiveStorage::Blob.count
    end
  end

  test "a staged upload hands its own file to the machine, and keeps it until the feed lets go" do
    feed = body = nil
    Tenant.switch(@tenant) do
      feed = Feed.create!(type: Feed::FILE, key: "clip.mov", title: "clip.mov")
      body = SecureRandom.random_bytes(3000)
      Staged.stage!(feed, path: "clip.mov", body: body, mime: "video/quicktime")
    end

    Tenant.switch(@tenant) { @staged = Resource::Machine.find(@machine.id).upload(feed.staged.download) }

    Tenant.switch(@tenant) do
      assert_equal 2, ActiveStorage::Blob.count
      assert_equal feed.upload.blob, LinkExchange.find_by(request: @staged["upload"]).blob
    end

    fetch(client_id: "box-client")
    assert_equal body, response.body.b

    Tenant.switch(@tenant) { Resource::Machine.find(@machine.id).forget(@staged["upload"]) }

    Tenant.switch(@tenant) do
      assert feed.reload.staged?
      assert_equal 2, ActiveStorage::Blob.count
      assert_equal body, feed.staged.download.read
    end
  end

  private

    def part(relayed, from, client_id:)
      token = machine_token(@tenant, client_id: client_id)
      at = "/link/uploads/#{relayed.request}"
      get "#{at}?from=#{from}", headers: { "HOST" => host, "Authorization" => "DPoP #{token}",
                                           "DPoP" => dpop_proof(token, url: "http://#{host}#{at}") }
    end

    def host
      "#{@tenant.subdomain}.xixo.test"
    end

    def path
      "/link/uploads/#{@staged['upload']}"
    end

    def fetch(client_id:)
      token = machine_token(@tenant, client_id: client_id)
      get path, headers: { "HOST" => host, "Authorization" => "DPoP #{token}",
                           "DPoP" => dpop_proof(token, url: "http://#{host}#{path}") }
    end
end
