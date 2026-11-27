# frozen_string_literal: true

require_relative "test_helper"

class RequestTest < Minitest::Test
  def request
    ForumSetup::Request.new(verb: "GET", url: "https://f.example/c/x/show.json",
                            headers: { "Api-Key" => "hunter2", "Api-Username" => "admin" }, body: nil)
  end

  def test_to_string_and_inspect_mask_the_key
    refute_includes request.to_s, "hunter2"
    refute_includes request.inspect, "hunter2"
    assert_includes request.to_s, "Api-Key: ********"
  end

  def test_the_headers_still_hold_the_key
    assert_equal "hunter2", request.headers["Api-Key"]
  end
end
