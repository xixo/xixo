require "test_helper"

class TodosToolTest < ActiveSupport::TestCase
  READ = %w[xixo:catalog:read].freeze
  WRITE = %w[xixo:catalog:read xixo:catalog:write].freeze

  setup do
    @tenant = Tenant.create!(subdomain: "todos-#{SecureRandom.hex(4)}", name: "Todos")

    Tenant.switch(@tenant) do
      @note = Feed.create!(type: Feed::NOTE, key: "Weekend", title: "Weekend", note: "Bring the ladder back")
    end
  end

  teardown { Current.reset }

  test "a todo with no list goes on To do, which is made for the person" do
    as("ada") do
      added = told(called(do: "add", text: "Bring the ladder back", due: "2026-12-19", from: @note.id.to_s))

      assert_equal "Bring the ladder back", added["text"]
      assert_equal "2026-12-19", added["due"]
      assert_equal @note.id.to_s, added["from"]
      assert_equal "To do", added.dig("list", "title")
      assert_equal [ "ada" ], TodoList.find(added["list_id"]).readers
      assert TodoList.find(added["list_id"]).inbox
    end
  end

  test "a todo whose source is no catalog item is added without one, and says so" do
    as("ada") do
      added = told(called(do: "add", list: "Groceries", text: "Rice", from: "user_query"))

      assert_equal "Rice", added["text"]
      assert_nil added["from"]
      assert_match "no catalog item this run found has the id user_query", added["ignored"]
    end
  end

  test "inside a run, a todo's source is kept only when the run has read or found that item" do
    as("ada") do
      Current.seen = Concurrent::Set.new

      unseen = told(called(do: "add", text: "Bread", from: @note.id.to_s))
      assert_nil unseen["from"]
      assert_match "no catalog item this run found", unseen["ignored"]

      Current.seen.add(@note.id)
      seen = told(called(do: "add", text: "Butter", from: @note.id.to_s))
      assert_equal @note.id.to_s, seen["from"]
      assert_nil seen["ignored"]
    end
  end

  test "a list named by title is made once and found again by any case" do
    as("ada") do
      first = told(called(do: "add", list: "Groceries", text: "Milk"))
      second = told(called(do: "add", list: "groceries", text: "Eggs"))

      assert_equal first.dig("list", "id"), second.dig("list", "id")
      assert_equal %w[Milk Eggs], second.dig("list", "open"), "an add says what the list now holds"

      shown = told(called(do: "show", id: first.dig("list", "id")))
      assert_equal %w[Milk Eggs], shown["open"].map { |todo| todo["text"] }
    end
  end

  test "checking, changing, and moving a todo" do
    as("ada") do
      milk = told(called(do: "add", list: "Groceries", text: "Milk"))

      assert told(called(do: "check", id: milk["id"]))["done"]
      assert_not told(called(do: "uncheck", id: milk["id"]))["done"]

      changed = told(called(do: "change", id: milk["id"], text: "Oat milk", due: "2026-12-20", list: "Errands"))
      assert_equal "Oat milk", changed["text"]
      assert_equal "2026-12-20", changed["due"]
      assert_equal "Errands", TodoList.find(changed["list_id"]).title

      assert_nil told(called(do: "change", id: milk["id"], due: ""))["due"]
      assert called(do: "change", id: milk["id"], due: "next week").error?
    end
  end

  test "one person's lists are hidden from another" do
    ada = as("ada") { told(called(do: "add", list: "Secret", text: "Buy a gift")) }

    as("bob") do
      assert_empty told(called(do: "lists"))["lists"]
      assert_match(/no list with id/, text(called(do: "show", id: ada.dig("list", "id"))))
      assert_match(/no todo with id/, text(called(do: "check", id: ada["id"])))
    end

    Tenant.switch(@tenant) { assert_nil Todo.find(ada["id"]).done_at }
  end

  test "reading needs the catalog and changing needs catalog write" do
    as("ada", scopes: READ) do
      assert_not called(do: "lists").error?
      assert_match(/does not carry xixo:catalog:write/, text(called(do: "add", text: "Milk")))
    end
  end

  test "an agent checks todos off for the person it speaks for, but removes no whole list" do
    list = as("ada") { told(called(do: "add", list: "Groceries", text: "Milk")) }

    Tenant.switch(@tenant) do
      Current.grant = @note.grant(scopes: WRITE, speaking_for: "ada")

      checked = told(called(do: "check", id: list["id"]))
      assert checked["done"]
      assert_equal "xixo", Todo.find(list["id"]).done_by

      assert_match(/only a person removes a whole list/, text(called(do: "remove_list", id: list.dig("list", "id"))))
      assert TodoList.exists?(list.dig("list", "id"))
    end
  end

  private

    def as(subject, scopes: WRITE)
      Tenant.switch(@tenant) do
        Current.grant = Grant.new(
          tenant: @tenant,
          claims: Masks::Client::Claims.new("sub" => subject, "scope" => scopes.join(" "),
                                            "tenant" => { "subdomain" => @tenant.subdomain })
        )
        yield
      ensure
        Current.grant = nil
      end
    end

    def called(**arguments)
      Tool::Todos.call(server_context: {}, **arguments)
    end

    def told(reply)
      assert_not reply.error?, text(reply)
      JSON.parse(text(reply))
    end

    def text(reply)
      reply.content.first[:text]
    end
end
