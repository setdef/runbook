# frozen_string_literal: true

require "json"
require "uri"
require_relative "command_failed"
require_relative "http_post"
require_relative "registered_app"

module RepoSetup
  # The last step of GitHub's App manifest flow: trades the code that GitHub
  # gave the browser for the App's ID and private key, through "Create a
  # GitHub App from a manifest". The code is the only credential: the
  # request sends no token. The answer also holds the App's client secret
  # and webhook secret, which this class drops.
  class ManifestConversion
    # The address of GitHub's conversion call, as a `format` string with the code in place of `%s`.
    URL = "https://api.github.com/app-manifests/%s/conversions"
    # The headers every conversion request sends.
    HEADERS = { "Accept" => "application/vnd.github+json", "User-Agent" => "setdef-runbook" }.freeze
    # The fields of GitHub's answer that the class keeps.
    FIELDS = %w[id slug name html_url pem].freeze

    # `http` is the port to the network (see HttpPost); `log` is where the
    # class says what it is about to send.
    def initialize(http:, log:)
      @http = http
      @log = log
    end

    def call(code)
      @log.puts "About to ask GitHub for the App's ID and private key: POST #{format(URL, 'CODE')}"
      response = @http.call(URI(format(URL, URI.encode_uri_component(code))), HEADERS)
      raise CommandFailed, refusal(response) unless response.status == 201

      app(response.body)
    rescue HttpPost::Failed => error
      raise CommandFailed, "GitHub gave no answer to POST #{format(URL, 'CODE')}: #{error.message}"
    end

    private

    def app(body)
      answer = JSON.parse(body)
      missing = FIELDS.reject { |field| answer.is_a?(Hash) && !answer[field].to_s.empty? }
      raise CommandFailed, "GitHub's answer has no #{missing.join(', ')}" unless missing.empty?

      RegisteredApp.new(**answer.slice(*FIELDS).transform_keys(&:to_sym))
    rescue JSON::ParserError
      raise CommandFailed, "GitHub's answer is not JSON"
    end

    def refusal(response)
      ["GitHub answered #{response.status}, not 201, to POST #{format(URL, 'CODE')}", github_message(response.body)]
        .compact.join(": ")
    end

    # The "message" of GitHub's error answer, or nil when it has none.
    def github_message(body)
      answer = JSON.parse(body)
      answer["message"] if answer.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end
  end
end
