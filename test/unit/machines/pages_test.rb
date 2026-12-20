require "test_helper"
require_relative "../../support/machines"

module AnsweredPages
  class << self
    attr_accessor :pages

    def asked = (@asked ||= [])
  end

  def page(url, headers: {}, limit: PublicFetch::MAX_BYTES)
    return super if AnsweredPages.pages.nil?

    AnsweredPages.asked << url.to_s
    held = AnsweredPages.pages[url.to_s] || raise(Resource::Machine::Refusal, "#{key}: xixo link said nothing answers")
    Resource::Machine::Pages::Page.new(status: held.status, headers: single(held.headers), body: held.body)
  end
end

Resource::Machine.prepend(AnsweredPages)

class PagesTest < ActiveSupport::TestCase
  include Machines

  Answered = Data.define(:status, :headers, :body)

  setup do
    @tenant = Tenant.create!(subdomain: "pages-#{SecureRandom.hex(4)}", name: "Pages")
    @machine = machine_on(@tenant)
    Tenant.switch(@tenant) do
      @curl = Resource::Curl.create!(key: "curl", name: "Fetch a page")
      @web = Resource::Web.create!(key: "web", name: "Snapshots")
      @machine.send(:merge_machine!, "internet" => true)
      @machine.reload.set_plan!("internet", true)
    end
    @asked = AnsweredPages.asked.clear
  end

  teardown do
    AnsweredPages.pages = nil
    Current.reset
  end

  test "internet access starts off, and an old or locked machine cannot turn it on" do
    Tenant.switch(@tenant) do
      fresh = machine_on(@tenant, key: "fresh").reload
      assert_equal [ false, false, "Update xixo link on it first." ], line(fresh).then { |held| [ held.on, held.possible, held.why ] }

      fresh.send(:merge_machine!, "internet" => true)
      assert_equal [ false, true ], line(fresh.reload).then { |held| [ held.on, held.possible ] }

      fresh.set_plan!("internet", true)
      assert fresh.reload.plans?("internet")

      fresh.send(:merge_machine!, "internet" => false)
      assert_equal [ false, false ], line(fresh.reload).then { |held| [ held.on, held.possible ] }

      fresh.update!(details: fresh.details.merge("local" => true))
      assert_nil line(fresh)
    end
  end

  test "a machine says whether it allows internet access, and an old one says nothing" do
    assert_equal true, Resource::Machine::Hello.from("internet" => true)["internet"]
    assert_equal false, Resource::Machine::Hello.from("internet" => false)["internet"]
    assert_nil Resource::Machine::Hello.from({})["internet"]
    assert_nil Resource::Machine::Hello.from("internet" => "yes")["internet"]
  end

  test "a page is read through the machine, its redirects followed" do
    answering(
      "http://router.home/" => Answered.new(302, { "Location" => [ "/status" ] }, ""),
      "http://router.home/status" => Answered.new(200, { "Content-Type" => [ "text/html; charset=utf-8" ] }, "<title>Router</title><p>All is well</p>")
    )

    got = as("alice") { @curl.command("get", url: "http://router.home/", machine: "box") }

    assert_equal [ "Router", "All is well", "box", 200 ], got.values_at(:title, :text, :machine, :status)
    assert_equal %w[http://router.home/ http://router.home/status], @asked
  end

  test "a redirect that never ends and a page that fails are refused" do
    answering("http://a.test/" => Answered.new(302, { "location" => [ "http://a.test/" ] }, ""), "http://b.test/" => Answered.new(404, {}, ""))

    as("alice") do
      assert_match(/too many redirects/, assert_raises(Resource::Failed) { @curl.command("get", url: "http://a.test/", machine: "box") }.message)
      assert_match(/answered 404/, assert_raises(Resource::Failed) { @curl.command("get", url: "http://b.test/", machine: "box") }.message)
    end
  end

  test "only an operator fetches through a machine, and only while its switch is on" do
    answering({})

    as("mallory") do
      error = assert_raises(Resource::Refused) { @curl.command("get", url: "http://a.test/", machine: "box") }
      assert_match(/no machine named box/, error.message)
      assert_raises(Resource::Refused) { @web.command("snapshot", url: "http://a.test/", machine: "box") }
    end

    as("alice") do
      assert_raises(Resource::Refused) { @curl.command("get", url: "http://a.test/", machine: "other") }
      @machine.set_plan!("internet", false)
      error = assert_raises(Resource::Refused) { @curl.command("get", url: "http://a.test/", machine: "box") }
      assert_match(/turns on Internet access/, error.message)
    end

    assert_empty @asked
  end

  test "a snapshot opens every part of a page through the machine" do
    skip "no browser to render with" unless Snapshot.available?

    answering(
      "http://router.home/" => Answered.new(200, { "content-type" => [ "text/html" ] },
                                            "<title>Router</title><script src='/said.js'></script><img src='http://elsewhere.test/a.png'>"),
      "http://router.home/said.js" => Answered.new(200, { "content-type" => [ "text/javascript" ] },
                                                   "addEventListener('load', () => document.body.append('All is well'))")
    )

    capture = Tenant.switch(@tenant) { Snapshot.of("http://router.home/", machine: @machine) }

    assert_equal "Router", capture.title
    assert_match(/All is well/, capture.text)
    assert_includes @asked, "http://elsewhere.test/a.png"
  end

  test "a snapshot of a page the machine cannot open fails with the machine's reason" do
    skip "no browser to render with" unless Snapshot.available?

    answering({})

    error = assert_raises(Snapshot::Failed) { Tenant.switch(@tenant) { Snapshot.of("http://router.home/", machine: @machine) } }
    assert_match(/xixo link said nothing answers/, error.message)
  end

  private

    def line(machine)
      machine.plan.find { |held| held.key == "internet" }
    end

    def as(subject)
      Tenant.switch(@tenant) do
        claims = Masks::Client::Claims.new("sub" => subject, "scope" => Grant::SIGN_IN.join(" "))
        Current.grant = Grant.new(tenant: @tenant, claims: claims)
        yield
      end
    end

    def answering(pages)
      AnsweredPages.pages = pages
    end
end
