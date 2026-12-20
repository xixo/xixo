require "test_helper"
require_relative "../support/machines"

class AskSessionTest < ActiveSupport::TestCase
  include Machines
  include ActiveJob::TestHelper

  SESSION = "11111111-1111-4111-8111-111111111111".freeze
  TURN = "22222222-2222-4222-8222-222222222222".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "kept-#{SecureRandom.hex(4)}", name: "Kept")
    @machine = machine_on(@tenant)
    Tenant.switch(@tenant) do
      @machine.update!(details: @machine.details.merge(
        "approved" => { "by" => "alice" },
        "machine" => @machine.details["machine"].merge("asks" => { "on" => true, "found" => [ "claude" ] })
      ))
    end
  end

  test "each turn of a session is kept on one note that only the person who asked can read" do
    Tenant.switch(@tenant) do
      first = tell
      second = tell("turn" => SecureRandom.uuid, "question" => "And the fan?", "said" => "It is fine.")

      assert_equal first, second
      assert first.asked?
      assert_equal [ "What broke?", "And the fan?" ], first.conversation.map(&:question)
      assert_equal [ "The pump.", "It is fine." ], first.conversation.map(&:said)
      assert_equal [ "alice" ], first.reload.readers
      assert_equal [ "done" ], first.analyses.pluck(:status).uniq
      assert_equal SESSION, AskSession.of(first).id
      assert_equal 0, Usage.new.asks
    end
  end

  test "a turn told twice is kept once, and a longer answer replaces it" do
    Tenant.switch(@tenant) do
      tell
      assert_no_enqueued_jobs(only: ConcludeAskJob) { tell }
      feed = tell("said" => "The pump. Replace it.")

      assert_equal [ "The pump. Replace it." ], feed.conversation.map(&:said)
    end
  end

  test "an answer is connected to the items it cites that the person can read" do
    Tenant.switch(@tenant) do
      seen = Feed.create!(type: Feed::NOTE, key: "Pump manual", origin: "feed")
      hidden = Feed.create!(type: Feed::NOTE, key: "Diary", origin: "feed", readers: [ "bob" ])
      feed = tell("said" => "The pump [feed #{seen.id}] [feed #{hidden.id}].")

      assert_equal [ seen.id ], feed.analyses.last.step_result("drew_on")
      assert_equal [ seen ], feed.connected.to_a
    end
  end

  test "nothing is kept from a machine nobody asks with, or from a malformed turn" do
    Tenant.switch(@tenant) do
      [ { "tool" => "bash" }, { "session" => "../x" }, { "turn" => 4 }, { "question" => "" }, { "said" => { "a" => 1 } } ].each do |bad|
        assert_no_difference("Feed.count", bad.inspect) { tell(bad) }
      end

      @machine.update!(details: @machine.details.except("approved"))
      assert_no_difference("Feed.count") { tell }
    end
  end

  test "a dev session keeps the folder it ran in, and only one the machine named" do
    Tenant.switch(@tenant) do
      assert_no_difference("Feed.count") { tell("folder" => "/Users/jon/code") }

      held = @machine.details["machine"]
      @machine.update!(details: @machine.details.merge("machine" => held.merge("asks" => held["asks"].merge("dev" => [ "/Users/jon/code" ]))))
      assert_equal "/Users/jon/code", AskSession.of(tell("folder" => "/Users/jon/code")).folder
    end
  end

  test "concluding titles and indexes the note without a model" do
    Tenant.switch(@tenant) do
      feed = tell
      assert_nothing_raised { ConcludeAskJob.perform_now(feed.id, feed.analyses.last.id) }
      assert_nil Current.grant
    end
  end

  private

    def tell(said = {})
      AskSession.told(@machine, { "tool" => "claude", "session" => SESSION, "turn" => TURN, "question" => "What broke?",
                                  "said" => "The pump." }.merge(said))
    end
end
