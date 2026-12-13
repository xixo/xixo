require "test_helper"

class RefusingTest < ActiveSupport::TestCase
  include Refusing

  Answer = Struct.new(:body)

  test "the reason a server gives is lifted out of its JSON, or its body is kept short" do
    assert_equal "Failed to load model", reason_given(Answer.new('{"error":{"message":"Failed to load model","type":"x"}}'))
    assert_equal "busy", reason_given(Answer.new('{"error":"busy"}'))
    assert_equal "no reason given", reason_given(Answer.new('{"error":{"code":7}}'))
    assert_equal "slow down", reason_given(Answer.new('{"message":"slow down"}'))
    assert_equal "no reason given", reason_given(Answer.new('["not","a","hash"]'))
    assert_equal "no reason given", reason_given(Answer.new(""))
    assert_equal "bad gateway", reason_given(Answer.new("bad   gateway\n"))
    assert_equal 120, reason_given(Answer.new("x" * 500)).length
  end
end
