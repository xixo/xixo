require "test_helper"

class TodoListsTest < ActionDispatch::IntegrationTest
  WRITE = %w[xixo:catalog:read xixo:catalog:write].freeze

  LISTS = <<~GQL.freeze
    { todoLists { id title inbox openCount todos { id text dueOn done madeBy source { id } } } }
  GQL

  ADD = <<~GQL.freeze
    mutation($text: String!, $listId: ID, $dueOn: ISO8601Date) {
      addTodo(input: { text: $text, listId: $listId, dueOn: $dueOn }) { todo { id text dueOn } list { id title inbox } }
    }
  GQL

  CHANGE = <<~GQL.freeze
    mutation($id: ID!, $done: Boolean, $text: String, $dueOn: ISO8601Date, $listId: ID) {
      changeTodo(input: { id: $id, done: $done, text: $text, dueOn: $dueOn, listId: $listId }) { todo { id text done dueOn listId } }
    }
  GQL

  SAVE = <<~GQL.freeze
    mutation($id: ID, $title: String!) { saveTodoList(input: { id: $id, title: $title }) { list { id title } } }
  GQL

  REMOVE = <<~GQL.freeze
    mutation($id: ID!) { removeTodo(input: { id: $id }) { id } }
  GQL

  REMOVE_LIST = <<~GQL.freeze
    mutation($id: ID!) { removeTodoList(input: { id: $id }) { id } }
  GQL

  setup do
    @tenant = Tenant.create!(subdomain: "lists-#{SecureRandom.hex(4)}", name: "Lists")
  end

  test "a todo with no list lands on To do, and is checked off, moved, and removed" do
    added = run_as("ada", ADD, text: "Bring the ladder back", dueOn: "2026-12-19").dig("data", "addTodo")

    assert added.dig("list", "inbox")
    assert_equal "To do", added.dig("list", "title")
    assert_equal "2026-12-19", added.dig("todo", "dueOn")

    id = added.dig("todo", "id")
    errands = run_as("ada", SAVE, title: "Errands").dig("data", "saveTodoList", "list", "id")

    changed = run_as("ada", CHANGE, id: id, done: true, dueOn: nil, listId: errands).dig("data", "changeTodo", "todo")
    assert changed["done"]
    assert_nil changed["dueOn"]
    assert_equal errands, changed["listId"]

    lists = run_as("ada", LISTS).dig("data", "todoLists")
    assert_equal [ "To do", "Errands" ], lists.map { |list| list["title"] }
    assert_equal [ 0, 0 ], lists.map { |list| list["openCount"] }
    assert_equal [ "Bring the ladder back" ], lists.last["todos"].map { |todo| todo["text"] }

    assert_equal id, run_as("ada", REMOVE, id: id).dig("data", "removeTodo", "id")
    assert_equal errands, run_as("ada", REMOVE_LIST, id: errands).dig("data", "removeTodoList", "id")
    Tenant.switch(@tenant) { assert_not TodoList.exists?(errands) }
  end

  test "one person cannot see or change another's lists" do
    added = run_as("ada", ADD, text: "Buy a gift for Bob").dig("data", "addTodo")

    assert_empty run_as("bob", LISTS).dig("data", "todoLists")
    assert_match(/no todo with id/, run_as("bob", CHANGE, id: added.dig("todo", "id"), done: true).dig("errors", 0, "message"))
    assert_match(/no list with id/, run_as("bob", ADD, text: "Peek", listId: added.dig("list", "id")).dig("errors", 0, "message"))
    assert_match(/no list with id/, run_as("bob", REMOVE_LIST, id: added.dig("list", "id")).dig("errors", 0, "message"))
  end

  test "changing a list needs catalog write" do
    body = run_as("ada", ADD, scopes: %w[xixo:catalog:read], text: "Milk")

    assert_nil body.dig("data", "addTodo")
    assert body["errors"].present?
  end

  test "a blank todo is refused" do
    assert_match(/Text can't be blank/, run_as("ada", ADD, text: "  ").dig("errors", 0, "message"))
  end

  private

    def run_as(subject, query, scopes: WRITE, **variables)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: subject, scopes: scopes,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: query, variables: variables }.to_json,
                       headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}",
                                  "CONTENT_TYPE" => "application/json" }
      response.parsed_body
    end
end
