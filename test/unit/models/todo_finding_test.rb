require "test_helper"
require_relative "../../support/fake_model_server"

class TodoFindingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    SearchIndex.reset!

    @server = FakeModelServer.current
    @server.reset!.serves("gemma3:4b", "llama3.1:8b")
    ENV["XIXO_INFERENCE_ORIGINS"] = @server.origin

    @tenant = Tenant.create!(subdomain: "found-#{SecureRandom.hex(4)}", name: "Found")

    Tenant.switch(@tenant) do
      Resource::Database.create!(key: "disk", name: "Storage").make_default_storage!
      Resource::OpenaiCompatible.create!(
        key: "ollama", name: "Local models",
        details: { "base_url" => @server.base_url, "models" => { "smart" => "llama3.1:8b", "fast" => "gemma3:4b" } }
      ).make_default_inference!
    end
  end

  teardown do
    ENV.delete("XIXO_INFERENCE_ORIGINS")
    Current.reset
  end

  test "a note's tasks land on the writer's To do list, and a later note that says one is done checks it off" do
    summarized("Bringing back the ladder.")
    @server.answer_json(todos: [ { text: "Bring the ladder back to the garage", due: "2026-12-19" },
                                 { text: "bring the LADDER back to the garage!", due: nil } ], done: [])
    first = noted("Bring the ladder back to the garage before Saturday.", "Weekend")

    todo = Tenant.switch(@tenant) do
      list = TodoList.find_by!(inbox: true)

      assert_equal [ "ada" ], list.readers
      assert_equal "xixo", list.made_by
      assert_equal 1, list.todos.count
      list.todos.first.tap do |held|
        assert_equal "Bring the ladder back to the garage", held.text
        assert_equal Date.new(2026, 12, 19), held.due_on
        assert_equal first.id, held.feed_id
        assert_equal "xixo", held.made_by
      end
    end

    summarized("The ladder is back.")
    @server.answer_json(todos: [], done: [ todo.id.to_s, "999999" ])
    noted("Put the ladder back in the garage today.", "Ladder")

    Tenant.switch(@tenant) do
      assert todo.reload.done?
      assert_equal "xixo", todo.done_by
    end
    assert(@server.prompts.last.include?("- #{todo.id}: Bring the ladder back to the garage"), "the open todos are listed")
  end

  test "a file that is not a note or a voice memo is not read for tasks" do
    Tenant.switch(@tenant) do
      feed = create_feed(mime: "text/plain", title: "chores.txt", locator_key: "inbox/chores.txt")

      assert_not Todo::Finding.wanted?(feed)
    end
  end

  test "another person's open todos stay out of the prompt" do
    Tenant.switch(@tenant) do
      TodoList.create!(title: "Secret", readers: [ "bob" ]).add!("Buy a gift for Ada")
    end

    summarized("Groceries.")
    @server.answer_json(todos: [], done: [])
    noted("Buy milk on the way home.", "Errands")

    assert_not(@server.prompts.any? { |prompt| prompt.include?("Buy a gift") })
  end

  private

    def summarized(said)
      @server.answer_json(summary: said, entities: [], tags: %w[home errands])
    end

    def noted(body, title)
      landed = Tenant.switch(@tenant) do
        Current.grant = Grant.new(tenant: @tenant, claims: Masks::Client::Claims.new(
          "sub" => "ada", "scope" => "xixo:catalog:read xixo:catalog:write", "tenant" => { "subdomain" => @tenant.subdomain }
        ))
        Intake.note!(body, title: title)
      ensure
        Current.grant = nil
      end

      perform_enqueued_jobs(only: AnalyzeFeedJob)
      landed.feed
    end
end
