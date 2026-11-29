require "test_helper"
require_relative "../../support/machines"

class CarriedTest < ActiveSupport::TestCase
  include Machines

  setup do
    @tenant = Tenant.create!(subdomain: "carried-#{SecureRandom.hex(4)}", name: "Carried")
    @machine = machine_on(@tenant)
  end

  test "bytes carried between machines add up by day, and the card sums the last thirty" do
    Tenant.switch(@tenant) do
      assert_equal 0, @machine.carried

      @machine.carried!(700)
      @machine.carried!(300)
      @machine.carried!(0)
      assert_equal 1000, @machine.reload.carried

      today = Resource::Machine::Uptime.today
      old = { (today - 31).iso8601 => 5_000, (today - 29).iso8601 => 2_000, "garbage" => 9 }
      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge("carried" => old.merge(today.iso8601 => 1000))))
      assert_equal 3000, @machine.reload.carried
      assert_equal 1000, @machine.carried(1)

      Resource::Machine.carried!(10, @machine, @machine, nil)
      assert_equal 3010, @machine.reload.carried
    end
  end

  test "health keeps the last thirty days of the count" do
    Tenant.switch(@tenant) do
      today = Resource::Machine::Uptime.today
      kept = (0..35).to_h { |n| [ (today - n).iso8601, 1 ] }
      @machine.update!(details: @machine.details.merge("machine" => @machine.machine.merge("carried" => kept)))

      @machine.heard!({ "uptime" => 1 })

      assert_equal 30, @machine.reload.machine["carried"].size
      assert_equal today.iso8601, @machine.machine["carried"].keys.max
    end
  end
end
