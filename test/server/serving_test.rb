require "test_helper"

class ServingTest < ActionDispatch::IntegrationTest
  include McpClient

  setup do
    @tenant = Tenant.create!(subdomain: "serve-#{SecureRandom.hex(4)}", name: "Serve")

    Tenant.switch(@tenant) { @store = Resource::Database.create!(key: "shelf", name: "Shelf") }

    connect!(@tenant)
  end

  test "a page someone kept is handed over as a download, in a sandbox that runs no script" do
    get content_of("page.html", "<script>fetch('/graphql')</script>", "text/html"), headers: reader

    assert_response :success
    assert_match(/\Aattachment;/, response.headers["Content-Disposition"])
    assert_match(/\Asandbox;/, response.headers["Content-Security-Policy"])
    assert_equal "nosniff", response.headers["X-Content-Type-Options"]
  end

  test "an svg is a document that can run script, so it is downloaded too" do
    get content_of("mark.svg", "<svg onload='alert(1)'/>", "image/svg+xml"), headers: reader

    assert_match(/\Aattachment;/, response.headers["Content-Disposition"])
    assert_match(/\Asandbox;/, response.headers["Content-Security-Policy"])
  end

  test "a photo opens in the browser, still sandboxed" do
    get content_of("beach.jpg", "\xFF\xD8\xFF".b, "image/jpeg"), headers: reader

    assert_match(/\Ainline;/, response.headers["Content-Disposition"])
    assert_match(/\Asandbox;/, response.headers["Content-Security-Policy"])
  end

  test "a pdf opens in the browser's viewer, which a sandbox would refuse to start" do
    get content_of("invoice.pdf", "%PDF-1.7", "application/pdf"), headers: reader

    assert_match(/\Ainline;/, response.headers["Content-Disposition"])
    assert_nil response.headers["Content-Security-Policy"]
  end

  test "asking for a download always downloads" do
    get "#{content_of('notes.txt', 'hello', 'text/plain')}?download=1", headers: reader

    assert_match(/\Aattachment;/, response.headers["Content-Disposition"])
    assert_equal "hello", response.body
  end

  test "a player gets the part of a video it asks for, and knows it may ask for parts" do
    clip = content_of("clip.mp4", "0123456789", "video/mp4", size: 10)

    get clip, headers: reader

    assert_response :success
    assert_equal "bytes", response.headers["Accept-Ranges"]
    assert_equal "0123456789", response.body

    get clip, headers: reader.merge("Range" => "bytes=2-5")

    assert_response :partial_content
    assert_equal "bytes 2-5/10", response.headers["Content-Range"]
    assert_equal "4", response.headers["Content-Length"]
    assert_equal "2345", response.body

    get clip, headers: reader.merge("Range" => "bytes=7-")

    assert_equal "bytes 7-9/10", response.headers["Content-Range"]
    assert_equal "789", response.body

    get clip, headers: reader.merge("Range" => "bytes=-3")

    assert_equal "bytes 7-9/10", response.headers["Content-Range"]
    assert_equal "789", response.body

    get clip, headers: reader.merge("Range" => "bytes=4-99")

    assert_equal "bytes 4-9/10", response.headers["Content-Range"]
    assert_equal "456789", response.body
  end

  test "a file whose resource was archived plays from an identical copy the caller can reach" do
    digest = Digest::SHA256.hexdigest("0123456789")
    clip = content_of("song.mp3", "gone", "audio/mpeg", size: 10)

    Tenant.switch(@tenant) do
      Reference.originals.where(resource: @store).update_all(digest: digest)
      @store.update_columns(archived_at: Time.current)
      @store = Resource::Database.create!(key: "attic", name: "Attic")
    end
    content_of("copy.mp3", "0123456789", "audio/mpeg", size: 10)
    Tenant.switch(@tenant) { Reference.originals.where(resource: @store).update_all(digest: digest) }

    get clip, headers: reader.merge("Range" => "bytes=2-5")

    assert_response :partial_content
    assert_equal "2345", response.body
    assert_match(/song\.mp3/, response.headers["Content-Disposition"])

    Tenant.switch(@tenant) { @store.update_columns(owner_subject: "somebody-else") }
    get clip, headers: reader

    assert_no_match(/0123456789/, response.body)
  end

  test "a file whose resource answers is read from that resource, even when a copy exists" do
    digest = Digest::SHA256.hexdigest("same")
    here = content_of("here.mp3", "here", "audio/mpeg", size: 4)

    Tenant.switch(@tenant) { @store = Resource::Database.create!(key: "attic", name: "Attic") }
    content_of("there.mp3", "there", "audio/mpeg", size: 5)
    Tenant.switch(@tenant) { Reference.originals.update_all(digest: digest) }

    get here, headers: reader

    assert_equal "here", response.body
  end

  test "a range past the end is refused, and one xixo cannot place is answered whole" do
    clip = content_of("clip.mp4", "0123456789", "video/mp4", size: 10)

    get clip, headers: reader.merge("Range" => "bytes=10-")

    assert_response :range_not_satisfiable
    assert_equal "bytes */10", response.headers["Content-Range"]

    get clip, headers: reader.merge("Range" => "bytes=0-1,4-5")

    assert_response :success
    assert_equal "0123456789", response.body

    unsized = content_of("unsized.mp4", "0123456789", "video/mp4")
    get unsized, headers: reader.merge("Range" => "bytes=2-5")

    assert_response :success
    assert_equal "0123456789", response.body
  end

  test "an upload that is not stored yet plays from where it is held, in the parts a player asks for" do
    feed = Tenant.switch(@tenant) do
      Feed.create!(type: Feed::FILE, key: "clip.mov").tap do |held|
        Staged.stage!(held, path: "phone/clip.mov", body: "0123456789", mime: "video/quicktime")
      end
    end

    get "/feeds/#{feed.id}/content", headers: reader

    assert_response :success
    assert_equal "video/quicktime", response.headers["Content-Type"]
    assert_match(/\Ainline;.*clip\.mov/, response.headers["Content-Disposition"])
    assert_equal "bytes", response.headers["Accept-Ranges"]
    assert_equal "0123456789", response.body

    get "/feeds/#{feed.id}/content", headers: reader.merge("Range" => "bytes=2-5")

    assert_response :partial_content
    assert_equal "bytes 2-5/10", response.headers["Content-Range"]
    assert_equal "2345", response.body

    get "/feeds/#{feed.id}/content", headers: reader.merge("Range" => "bytes=10-")

    assert_response :range_not_satisfiable
  end

  test "a file xixo stored itself knows its size, so a player gets the parts it asks for" do
    reference = Tenant.switch(@tenant) do
      locator = @store.upload("stored.mp4", "0123456789")
      create_feed(mime: "video/mp4", resource: @store, locator_key: "stored.mp4", locator: locator).references.first
    end

    get "/references/#{reference.id}/content", headers: reader

    assert_response :success
    assert_equal "10", response.headers["Content-Length"]
    assert_equal "0123456789", response.body

    get "/references/#{reference.id}/content", headers: reader.merge("Range" => "bytes=2-5")

    assert_response :partial_content
    assert_equal "bytes 2-5/10", response.headers["Content-Range"]
    assert_equal "2345", response.body
  end

  test "an item with no upload held has nothing to serve" do
    feed = Tenant.switch(@tenant) { create_feed(mime: "video/mp4", resource: @store, locator_key: "placed.mp4") }

    get "/feeds/#{feed.id}/content", headers: reader

    assert_response :not_found
  end

  private

    def reader
      host_for(@tenant).merge(bearer(@tenant, [ "xixo:catalog:read" ]))
    end

    def content_of(name, body, mime, size: nil)
      reference = Tenant.switch(@tenant) do
        @store.upload(name, body)
        create_feed(mime: mime, resource: @store, locator_key: name, locator: { "key" => name }).references.first.tap do |held|
          held.update!(size: size) if size
        end
      end

      "/references/#{reference.id}/content"
    end
end
