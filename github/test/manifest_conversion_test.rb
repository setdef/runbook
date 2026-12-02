# frozen_string_literal: true

require_relative "test_helper"

class ManifestConversionTest < Minitest::Test
  CODE = "a180b1a3d263c81bc6441d7b990bae27d4c10679"
  PEM = "-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n"
  ANSWER = { "id" => 123_456, "slug" => "cutter-for-setdef", "name" => "Cutter for setdef",
             "html_url" => "https://github.com/apps/cutter-for-setdef", "pem" => PEM,
             "client_id" => "Iv1.x", "client_secret" => "CLIENT-SECRET", "webhook_secret" => "WEBHOOK-SECRET" }.freeze

  # Answers every request with `response`, or raises `error`, and keeps the requests.
  class FakeHttp
    attr_reader :requests

    def initialize(response: nil, error: nil)
      @response = response
      @error = error
      @requests = []
    end

    def call(uri, headers)
      @requests << [uri, headers]
      raise @error if @error

      @response
    end
  end

  def setup
    @log = StringIO.new
  end

  def convert(http) = RepoSetup::ManifestConversion.new(http: http, log: @log).call(CODE)

  def answer(status, body) = FakeHttp.new(response: RepoSetup::HttpPost::Response.new(status: status, body: body))

  def test_posts_the_code_to_github_with_no_credential
    http = answer(201, JSON.generate(ANSWER))
    convert(http)

    uri, headers = http.requests.fetch(0)
    assert_equal "https://api.github.com/app-manifests/#{CODE}/conversions", uri.to_s
    assert_equal "application/vnd.github+json", headers["Accept"]
    refute(headers.keys.any? { |name| name.casecmp?("Authorization") })
    assert headers["User-Agent"]
  end

  def test_keeps_the_code_within_the_path
    http = answer(201, JSON.generate(ANSWER))
    RepoSetup::ManifestConversion.new(http: http, log: @log).call("a/../b?c")

    assert_equal "/app-manifests/a%2F..%2Fb%3Fc/conversions", http.requests.fetch(0).first.path
  end

  def test_says_what_it_is_about_to_do_without_the_code
    convert(answer(201, JSON.generate(ANSWER)))

    assert_equal "About to ask GitHub for the App's ID and private key: POST https://api.github.com/app-manifests/CODE/conversions\n",
                 @log.string
  end

  def test_returns_the_app_with_its_id_slug_page_and_key
    app = convert(answer(201, JSON.generate(ANSWER)))

    assert_equal [123_456, "cutter-for-setdef", "Cutter for setdef", "https://github.com/apps/cutter-for-setdef", PEM],
                 [app.id, app.slug, app.name, app.html_url, app.pem]
    assert_equal "https://github.com/apps/cutter-for-setdef/installations/new", app.install_url
  end

  def test_keeps_no_other_secret_and_never_shows_the_key
    app = convert(answer(201, JSON.generate(ANSWER)))

    [app.inspect, app.to_s, app.to_h.except(:pem).to_s].each do |text|
      refute_includes text, "MIIE"
      refute_includes text, "CLIENT-SECRET"
      refute_includes text, "WEBHOOK-SECRET"
    end
    assert_equal %i[id slug name html_url pem], app.to_h.keys
  end

  def test_a_refusal_gives_githubs_message_and_never_the_code
    error = assert_raises(RepoSetup::CommandFailed) do
      convert(answer(404, JSON.generate("message" => "Not Found", "documentation_url" => "https://docs.github.com")))
    end

    assert_includes error.message, "404"
    assert_includes error.message, "Not Found"
    refute_includes error.message, CODE
  end

  def test_a_refusal_with_no_json_gives_the_status
    error = assert_raises(RepoSetup::CommandFailed) { convert(answer(502, "<html>bad gateway</html>")) }

    assert_includes error.message, "502"
  end

  def test_an_answer_without_the_key_fails_without_repeating_the_answer
    error = assert_raises(RepoSetup::CommandFailed) { convert(answer(201, JSON.generate(ANSWER.except("pem")))) }

    assert_includes error.message, "pem"
    refute_includes error.message, "CLIENT-SECRET"
  end

  def test_an_answer_that_is_not_json_fails
    assert_raises(RepoSetup::CommandFailed) { convert(answer(201, "not json")) }
  end

  def test_no_answer_fails_without_the_code
    error = assert_raises(RepoSetup::CommandFailed) do
      convert(FakeHttp.new(error: RepoSetup::HttpPost::Failed.new("Net::OpenTimeout: execution expired")))
    end

    assert_includes error.message, "execution expired"
    refute_includes error.message, CODE
  end
end
