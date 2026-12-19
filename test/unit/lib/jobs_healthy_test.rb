require "test_helper"
require "open3"

class JobsHealthyTest < ActiveSupport::TestCase
  test "a container without a worker is told so" do
    _, said, status = Open3.capture3({ "RAILS_ENV" => "test" }, Rails.root.join("bin/jobs-healthy").to_s)

    assert_equal 1, status.exitstatus
    assert_match(/\Ano worker on .* has sent a heartbeat/, said)
  end
end
