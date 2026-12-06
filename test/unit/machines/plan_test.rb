require "test_helper"

class PlanTest < ActiveSupport::TestCase
  Uptime = Resource::Machine::Uptime
  Plan = Resource::Machine::Plan

  test "a day the machine is heard from is noted once, and only the last fourteen are kept" do
    today = Date.new(2026, 11, 29)
    days = (1..20).map { |n| (today - n).iso8601 }

    noted = Uptime.noted(days + [ "garbage", 5 ], today)
    assert_equal 14, noted.size
    assert_equal today.iso8601, noted.last
    assert_equal noted, Uptime.noted(noted, today)
  end

  test "online days count the last ten days, today included, and nine of them make a machine steady" do
    today = Date.new(2026, 11, 29)
    nine = (0..8).map { |n| (today - n).iso8601 }

    assert_equal 9, Uptime.online_days(nine, today)
    assert Uptime.steady?(nine, today)
    assert_not Uptime.steady?(nine.drop(1), today)
    assert_equal 0, Uptime.online_days((10..13).map { |n| (today - n).iso8601 }, today)
    assert_equal 0, Uptime.online_days(nil, today)
  end

  test "the plan keeps files on the server's own machine, on a server, and on a machine online nine days in ten" do
    folders = [ "/srv/media", "/srv/inbox" ]

    keep = Plan.lines({ "kind" => "laptop" }, folders: folders, writable: [ "/srv/inbox" ], online: 3).find { |line| line.key == "keep" }
    assert_equal "Keep no files.", keep.says
    assert_equal "It has been online 3 of the last 10 days. Files are kept on a server, or a machine online nine of the last ten days.", keep.why
    assert_not keep.possible
    assert_not keep.on

    steady = Plan.lines({ "kind" => "laptop" }, folders: folders, writable: [ "/srv/inbox" ], online: 9).find { |line| line.key == "keep" }
    assert_equal "Keep files, and host spaces, in inbox.", steady.says
    assert_equal "It has been online 9 of the last 10 days.", steady.why
    assert steady.on

    server = Plan.lines({ "kind" => "server" }, folders: folders, writable: folders, online: 0).find { |line| line.key == "keep" }
    assert_equal "Keep files, and host spaces, in media and inbox.", server.says
    assert_equal "It is a server.", server.why

    local = Plan.lines({}, folders: folders, writable: [ "/srv/inbox" ], online: 0, local: true).find { |line| line.key == "keep" }
    assert_equal "It is the server's own machine.", local.why
    assert local.on

    off = Plan.lines({ "kind" => "server" }, folders: folders, writable: folders, off: [ "keep" ]).find { |line| line.key == "keep" }
    assert off.possible
    assert_not off.on

    none = Plan.lines({ "kind" => "server" }, folders: folders, writable: []).find { |line| line.key == "keep" }
    assert_equal "Keep no files.", none.says
    assert_match(/shares no folder writable/, none.why)

    assert_equal %w[catalog keep extract models], Plan.lines({}, folders: folders, writable: []).map(&:key)
  end
end
