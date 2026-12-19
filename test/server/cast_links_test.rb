require "test_helper"

class CastLinksTest < ActionDispatch::IntegrationTest
  include McpClient

  SPEAKER = { "User-Agent" => "Mozilla/5.0 (X11; Linux armv7l) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.83 Safari/537.36 CrKey/1.29" }.freeze

  setup do
    @tenant = Tenant.create!(subdomain: "cast-#{SecureRandom.hex(4)}", name: "Cast")
    Tenant.switch(@tenant) { @store = Resource::Database.create!(key: "shelf", name: "Shelf") }
    connect!(@tenant)
  end

  test "a speaker plays a song from its link, in parts, without signing in" do
    url = link_to(song)

    get url, headers: speaker

    assert_response :success
    assert_equal "0123456789", response.body
    assert_equal "audio/mpeg", response.media_type
    assert_equal "private, no-store", response.headers["Cache-Control"]

    get url, headers: speaker.merge("Range" => "bytes=2-5")

    assert_response :partial_content
    assert_equal "2345", response.body
  end

  test "a link ends in a file name, and names the type the way speakers do" do
    url = link_to(kept("song.M4A", "audio/x-m4a"))

    assert_match(%r{\A/cast/song\.m4a\?token=}, url)
    get url, headers: speaker
    assert_equal "audio/mp4", response.media_type
  end

  test "a link stops working after six hours" do
    url = link_to(song)

    travel(CastLink::LASTS + 1.minute) { get url, headers: speaker }

    assert_response :not_found
  end

  test "a link stops working when its maker can no longer read the song" do
    held = song
    url = link_to(held)
    Tenant.switch(@tenant) { held.feed.update_columns(readers: [ "someone-else" ]) }

    get url, headers: speaker

    assert_response :not_found
  end

  test "a changed link, no link, and another tenant's link open nothing" do
    url = link_to(song)
    other = Tenant.create!(subdomain: "other-#{SecureRandom.hex(4)}", name: "Other")

    get url.sub("token=", "token=x"), headers: speaker
    assert_response :not_found

    get "/cast", headers: speaker
    assert_response :not_found

    get url, headers: host_for(other).merge(SPEAKER)
    assert_response :not_found
  end

  test "only songs and covers the caller can read get a link" do
    private_song = song
    Tenant.switch(@tenant) { private_song.feed.update_columns(readers: [ "someone-else" ]) }
    document = kept("invoice.pdf", "application/pdf")

    assert_empty links([ path(private_song), path(document), "/graphql", "//example.com/references/1/content" ])
  end

  test "too many links at once are refused" do
    reply = ask(Array.new(CastLink::MOST + 1) { |n| "/references/#{n}/content" })

    assert_match(/200 links or fewer/, reply.dig("errors", 0, "message"))
  end

  private

    def speaker = host_for(@tenant).merge(SPEAKER)

    def song = kept("song.mp3", "audio/mpeg")

    def kept(name, mime)
      Tenant.switch(@tenant) do
        @store.upload(name, "0123456789")
        create_feed(mime: mime, resource: @store, locator_key: name, locator: { "key" => name }).references.first.tap { |held| held.update!(size: 10) }
      end
    end

    def path(reference) = "/references/#{reference.id}/content"

    def link_to(reference) = links([ path(reference) ]).sole.fetch("url")

    def links(paths) = ask(paths).dig("data", "castLinks")

    def ask(paths)
      post "/graphql", headers: host_for(@tenant).merge(bearer(@tenant, %w[xixo:catalog:read])), as: :json, params: {
        query: "query($paths: [String!]!) { castLinks(paths: $paths) { path url contentType } }",
        variables: { paths: paths }
      }
      response.parsed_body
    end
end
