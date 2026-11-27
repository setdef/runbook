# frozen_string_literal: true

require "json"
require_relative "request"
require_relative "request_failed"

module ForumSetup
  # The Discourse API calls this setup makes. Builds each request, says on
  # `log` what it is about to do, sends it through `gateway`, and raises
  # RequestFailed on any answer but success (a 404 is nil where a missing
  # record is an answer).
  class Discourse
    def initialize(site:, api_key:, gateway:, log:)
      @site = site
      @api_key = api_key
      @gateway = gateway
      @log = log
    end

    # The category with this slug, or nil when there is none.
    def find_category(slug)
      response = send_request("GET", "/c/#{slug}/show.json", nil, "look for the category #{slug}", missing_ok: true)
      response&.json&.fetch("category")
    end

    def create_category(body)
      send_request("POST", "/categories.json", body, "create the category #{body[:slug]}").json.fetch("category")
    end

    def update_category(id, body)
      send_request("PUT", "/categories/#{id}.json", body, "update the settings of category #{id}")
    end

    def first_post_id(topic_id)
      send_request("GET", "/t/#{topic_id}.json", nil, "find the first post of topic #{topic_id}")
        .json.fetch("post_stream").fetch("posts").first.fetch("id")
    end

    # The text of a post as Discourse stores it, or nil when the answer has none.
    def post_raw(post_id)
      send_request("GET", "/posts/#{post_id}.json", nil, "read the text of post #{post_id}").json["raw"]
    end

    def replace_post(post_id, raw:, edit_reason:)
      send_request("PUT", "/posts/#{post_id}.json", { post: { raw: raw, edit_reason: edit_reason } },
                   "replace the text of post #{post_id}")
    end

    private

    def send_request(verb, path, body, purpose, missing_ok: false)
      @log.puts "About to #{purpose}: #{verb} #{path}"
      response = @gateway.call(build(verb, path, body))
      return nil if missing_ok && response.status == 404
      return response if response.success?

      messages = response.error_messages
      raise RequestFailed, ["#{verb} #{path} failed with HTTP #{response.status}", *messages].join("\n  ")
    end

    def build(verb, path, body)
      headers = { "Api-Key" => @api_key, "Api-Username" => @site.api_user, "Accept" => "application/json" }
      headers["Content-Type"] = "application/json" if body
      Request.new(verb: verb, url: "#{@site.url}#{path}", headers: headers, body: body && JSON.generate(body))
    end
  end
end
