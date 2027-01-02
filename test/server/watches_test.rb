require "test_helper"

class WatchesTest < ActionDispatch::IntegrationTest
  KEEP = <<~GQL.freeze
    mutation($id: ID!, $seconds: Float!, $length: Float, $finished: Boolean) {
      keepWatch(input: { feedId: $id, seconds: $seconds, length: $length, finished: $finished }) { watch { feedId seconds length finished } }
    }
  GQL
  WATCHES = "query($ids: [ID!]!) { watches(feedIds: $ids) { feedId seconds finished } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "watches-#{SecureRandom.hex(4)}", name: "Watches")
    connect!(@tenant)
    Tenant.switch(@tenant) do
      @film = create_feed(mime: "video/mp4", locator_key: "Movies/One (2001).mp4")
      @other = create_feed(mime: "video/x-matroska", locator_key: "Movies/Two (2002).mkv")
      @song = create_feed(mime: "audio/mpeg", locator_key: "music/one.mp3")
    end
  end

  test "a video starts again where the person stopped, and a later place replaces the earlier one" do
    assert_equal({ "feedId" => @film.id.to_s, "seconds" => 600.0, "length" => 5400.0, "finished" => false }, kept(@film, 600, length: 5400))
    assert_equal 1260.5, kept(@film, 1260.5, length: 5400)["seconds"]

    assert_equal [ { "feedId" => @film.id.to_s, "seconds" => 1260.5, "finished" => false } ], watches(@film, @other)
    assert_equal 1, Tenant.switch(@tenant) { Watch.count }
  end

  test "a place in a video's last moments counts as finished and starts it from the beginning" do
    assert_equal [ 0.0, true ], kept(@film, 5300, length: 5400).values_at("seconds", "finished")
    assert_equal [ 0.0, true ], kept(@other, 40, finished: true).values_at("seconds", "finished")
    assert_equal [ 40.0, false ], kept(@other, 40).values_at("seconds", "finished")
    assert_equal [ 0.0, true ], kept(@film, 9000, length: 5400).values_at("seconds", "finished")
  end

  test "a video's frames say which second of it they show, and its file says none" do
    Tenant.switch(@tenant) do
      store = Resource.internal!(:derived)
      [ 12.5, 40.0 ].each_with_index do |at, index|
        key = "#{@film.id}/frame-0#{index}.jpg"
        Reference.record!(feed: @film, resource: store, locator: store.upload(key, "jpeg").merge("at" => at),
                          locator_key: key, role: Reference::FRAME, mime: Reference::RENDERED_AS)
      end
    end

    held = execute("query($id: ID!) { feed(id: $id) { references { role at } } }", variables: { id: @film.id })
           .dig("data", "feed", "references")

    assert_equal [ 12.5, 40.0 ], held.select { |one| one["role"] == "frame" }.pluck("at").sort
    assert_equal [ nil ], held.select { |one| one["role"] == "original" }.pluck("at")
  end

  test "one person's place is not another's" do
    kept(@film, 600)
    kept(@film, 90, as: bearer(subject: "someone-else"))

    assert_equal [ 600.0 ], watches(@film).pluck("seconds")
    assert_equal [ 90.0 ], watches(@film, as: bearer(subject: "someone-else")).pluck("seconds")
  end

  test "only a video the person can read keeps a place" do
    said = execute(KEEP, variables: { id: @song.id, seconds: 10 })
    assert_equal "Only a video keeps a place.", said["errors"].sole["message"]

    said = execute(KEEP, variables: { id: 0, seconds: 10 })
    assert_equal "no feed with id 0", said["errors"].sole["message"]
    assert_equal [], watches(0)
  end

  private

    def kept(feed, seconds, length: nil, finished: false, as: bearer)
      said = execute(KEEP, variables: { id: feed.id, seconds: seconds, length: length, finished: finished }, as: as)
      said.dig("data", "keepWatch", "watch") || flunk(said.to_json)
    end

    def watches(*feeds, as: bearer)
      execute(WATCHES, variables: { ids: feeds.map { |feed| feed.respond_to?(:id) ? feed.id : feed } }, as: as).dig("data", "watches")
    end

    def execute(query, variables: {}, as: bearer)
      post "/graphql", params: { query: query, variables: variables }.to_json,
                       headers: host.merge(as, "CONTENT_TYPE" => "application/json")
      response.parsed_body
    end

    def bearer(subject: "owner")
      token = issuer.mint(subdomain: @tenant.subdomain, subject: subject, scopes: Grant::SCOPES,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      { "Authorization" => "Bearer #{token}" }
    end

    def host = { "HOST" => "#{@tenant.subdomain}.xixo.test" }
end
