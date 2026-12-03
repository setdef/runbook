# frozen_string_literal: true

require_relative "test_helper"
require "socket"

class HttpPostTest < Minitest::Test
  # A server on 127.0.0.1 that takes one request, keeps its head, and
  # answers with `reply`, or never answers when `reply` is nil.
  class OneRequestServer
    attr_reader :head

    def initialize(reply)
      @server = TCPServer.new("127.0.0.1", 0)
      @thread = Thread.new do
        client = @server.accept
        @head = read_head(client)
        reply ? client.write(reply) : sleep
        client.close
      end
    end

    def uri(path) = URI("http://127.0.0.1:#{@server.addr[1]}#{path}")

    def close
      @thread.kill.join
      @server.close
    end

    private

    def read_head(client)
      lines = []
      while (line = client.gets) && line != "\r\n"
        lines << line.chomp
      end
      lines
    end
  end

  def serve(reply)
    @server = OneRequestServer.new(reply)
  end

  def teardown
    @server&.close
  end

  def test_posts_with_the_headers_and_returns_the_status_and_body
    serve("HTTP/1.1 201 Created\r\nContent-Length: 9\r\nConnection: close\r\n\r\n{\"id\":1}\n")

    response = RepoSetup::HttpPost.new.call(@server.uri("/app-manifests/abc/conversions"), { "Accept" => "application/vnd.github+json" })

    assert_equal [201, "{\"id\":1}\n"], [response.status, response.body]
    assert_equal "POST /app-manifests/abc/conversions HTTP/1.1", @server.head.first
    assert_includes @server.head, "Accept: application/vnd.github+json"
  end

  def test_gives_up_after_the_time_limit_without_naming_the_path
    serve(nil)

    error = assert_raises(RepoSetup::HttpPost::Failed) do
      RepoSetup::HttpPost.new(timeout: 0.2).call(@server.uri("/app-manifests/secret-code/conversions"), {})
    end

    refute_includes error.message, "secret-code"
  end

  def test_fails_cleanly_on_an_answer_that_is_not_http
    serve("garbage\r\n\r\n")

    error = assert_raises(RepoSetup::HttpPost::Failed) { RepoSetup::HttpPost.new.call(@server.uri("/app-manifests/secret-code/conversions"), {}) }

    refute_includes error.message, "secret-code"
  end

  def test_says_why_when_nothing_listens
    server = TCPServer.new("127.0.0.1", 0)
    uri = URI("http://127.0.0.1:#{server.addr[1]}/app-manifests/secret-code/conversions")
    server.close

    error = assert_raises(RepoSetup::HttpPost::Failed) { RepoSetup::HttpPost.new.call(uri, {}) }

    refute_includes error.message, "secret-code"
  end

  def test_has_a_time_limit_of_thirty_seconds_by_default
    assert_equal 30, RepoSetup::HttpPost::TIMEOUT_SECONDS
  end
end
