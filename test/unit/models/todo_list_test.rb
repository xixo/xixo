require "test_helper"

class TodoListTest < ActiveSupport::TestCase
  setup do
    @tenant = Tenant.create!(subdomain: "lists-#{SecureRandom.hex(4)}", name: "Lists")
  end

  test "todo wording is recognized without asking a model" do
    Tenant.switch(@tenant) do
      [
        "Add milk and eggs to my groceries list",
        "What do I still have to do?",
        "show my todos",
        "Remind me to call the plumber",
        "Check the milk off",
        "What is on the shopping list?",
        "remove eggs from our list",
        "Which tasks are due this week?",
        "Add rice and tea to y groceries list",
        "put bread on a shopping list"
      ].each { |asked| assert TodoList.meant?(asked, grant: nil), asked }
    end
  end

  test "questions about what someone keeps are left to the answering model" do
    Tenant.switch(@tenant) do
      [
        "What did I save this week?",
        "Find my most recent receipt",
        "list my receipts from October",
        "What is this?",
        "How much did I spend on groceries?",
        "add the song to a playlist"
      ].each { |asked| assert_not TodoList.meant?(asked, grant: nil), asked }
    end
  end

  test "a list someone can see is recognized by its title" do
    Tenant.switch(@tenant) do
      TodoList.create!(title: "Hardware store")

      assert TodoList.meant?("put wood glue on hardware store", grant: nil)
      assert TodoList.meant?("add tea to y hardware store", grant: nil)
      assert_not TodoList.meant?("when does the hardware store open?", grant: nil)
    end
  end

  test "a list asked for in lowercase is made with a capital, and found again in any case" do
    Tenant.switch(@tenant) do
      made = TodoList.named!("groceries", grant: nil)

      assert_equal "Groceries", made.title
      assert_equal made, TodoList.named!("GROCERIES", grant: nil)
      assert_equal "iPhone apps", TodoList.named!("iPhone apps", grant: nil).title
    end
  end
end
