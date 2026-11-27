# frozen_string_literal: true

require "json"
require_relative "response"

module ForumSetup
  # A port that sends nothing. It prints each request, with the key masked,
  # and answers as though the category exists, so the later requests show
  # too. The ids it answers with are the words CATEGORY_ID, TOPIC_ID, and
  # POST_ID. It knows nothing of the category's settings or text, so a dry
  # run reports each of them as a change.
  class DryRunGateway
    def initialize(out)
      @out = out
    end

    def call(request)
      @out.puts request, ""
      Response.new(status: 200, body: JSON.generate(answer_to(request.path)))
    end

    private

    def answer_to(path)
      case path
      when %r{\A/c/.+/show\.json} then { category: { id: "CATEGORY_ID", topic_url: "/t/about-the-category/TOPIC_ID" } }
      when %r{\A/t/.+\.json} then { post_stream: { posts: [{ id: "POST_ID" }] } }
      else {}
      end
    end
  end
end
