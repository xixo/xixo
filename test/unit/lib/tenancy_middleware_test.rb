require "test_helper"

class TenancyMiddlewareTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "streams", name: "Streams")
    Tenant.switch(@tenant) { Feed.create!(type: Feed::FILE, key: "Streamed", title: "Streamed") }
  end

  test "a streamed body reads its tenant's rows after the app has returned" do
    seen = []
    app = lambda do |_env|
      [ 200, {}, Enumerator.new { |out| seen << Feed.count; out << "x" } ]
    end

    _status, _headers, body = Tenancy::Middleware.new(app).call(Rack::MockRequest.env_for("http://streams.xixo.test/"))
    body.each { |_chunk| }
    body.close if body.respond_to?(:close)

    assert_equal [ 1 ], seen
    assert_equal 0, Feed.unscoped.count
  end

  test "an array body is passed through as it is" do
    held = [ "ok" ]
    app = ->(_env) { [ 200, {}, held ] }

    _status, _headers, body = Tenancy::Middleware.new(app).call(Rack::MockRequest.env_for("http://streams.xixo.test/"))

    assert_same held, body
  end
end
