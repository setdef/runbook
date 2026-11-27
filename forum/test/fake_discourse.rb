# frozen_string_literal: true

require "json"

# A Discourse that lives in memory and answers the calls the setup makes. It
# is the gateway port: `call(request)` returns a Response. `requests` lists
# what it received, and `fail_with` makes the next matching call fail. It
# stores a post's text and a category's incoming address as Discourse does:
# without trailing whitespace, and in lower case.
class FakeDiscourse
  attr_reader :requests, :categories, :posts

  def initialize(api_key: "secret-key")
    @api_key = api_key
    @requests = []
    @categories = {}
    @posts = {}
    @failures = {}
    @next_id = 100
  end

  # A category that exists already, with these settings, such as
  # "email_in" => "a@b.example", and this About text.
  def with_category(slug, topic_raw: "Default description", **settings)
    create_category("slug" => slug, "name" => slug.capitalize, **settings.transform_keys(&:to_s))
    topic_id = topic_id_of(categories.values.last)
    @posts[topic_id][:raw] = topic_raw
    self
  end

  # Fails calls whose "VERB path" equals `route`, with this status and body.
  def fail_with(route, status, body)
    @failures[route] = [status, body]
  end

  def call(request)
    @requests << request
    return respond(403, errors: ["You are not permitted to view the requested resource."]) unless authorized?(request)

    failure = @failures["#{request.verb} #{request.path}"]
    return ForumSetup::Response.new(status: failure[0], body: failure[1]) if failure

    route(request)
  end

  def topic_id_of(category) = category["topic_url"].split("/").last.to_i

  def verbs = requests.map { |r| "#{r.verb} #{r.path}" }

  private

  def authorized?(request)
    request.headers["Api-Key"] == @api_key && request.headers["Api-Username"] == "admin"
  end

  def route(request)
    body = request.body ? JSON.parse(request.body) : {}
    case [request.verb, request.path]
    in ["GET", %r{\A/c/(.+)/show\.json\z}] then show_category(Regexp.last_match(1))
    in ["POST", "/categories.json"] then post_category(body)
    in ["PUT", %r{\A/categories/(\d+)\.json\z}] then update_category(Regexp.last_match(1).to_i, body)
    in ["GET", %r{\A/t/(\d+)\.json\z}] then show_topic(Regexp.last_match(1).to_i)
    in ["GET", %r{\A/posts/(\d+)\.json\z}] then show_post(Regexp.last_match(1).to_i)
    in ["PUT", %r{\A/posts/(\d+)\.json\z}] then update_post(Regexp.last_match(1).to_i, body)
    else respond(404, errors: ["not found"])
    end
  end

  def show_category(slug)
    category = categories[slug]
    category ? respond(200, category: category) : respond(404, errors: ["not found"])
  end

  def post_category(body)
    return respond(422, errors: ["Name has already been taken"]) if categories.key?(body["slug"])

    respond(200, category: create_category(body))
  end

  def create_category(body)
    id = (@next_id += 1)
    topic_id = (@next_id += 1)
    @posts[topic_id] = { id: (@next_id += 1), raw: "" }
    categories[body["slug"]] = body.merge("id" => id, "topic_url" => "/t/about-#{body['slug']}/#{topic_id}")
  end

  def update_category(id, body)
    category = categories.values.find { |c| c["id"] == id }
    return respond(404, errors: ["not found"]) unless category

    category.merge!(body)
    category["email_in"] = category["email_in"].to_s.strip.downcase if body.key?("email_in")
    respond(200, category: category)
  end

  def show_topic(topic_id)
    post = posts[topic_id]
    post ? respond(200, post_stream: { posts: [{ id: post[:id] }] }) : respond(404, errors: ["not found"])
  end

  def show_post(post_id)
    post = posts.values.find { |p| p[:id] == post_id }
    post ? respond(200, id: post_id, raw: post[:raw]) : respond(404, errors: ["not found"])
  end

  def update_post(post_id, body)
    post = posts.values.find { |p| p[:id] == post_id }
    return respond(404, errors: ["not found"]) unless post

    post[:raw] = body.dig("post", "raw").rstrip
    respond(200, post: { id: post_id })
  end

  def respond(status, payload)
    ForumSetup::Response.new(status: status, body: JSON.generate(payload))
  end
end
