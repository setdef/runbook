# frozen_string_literal: true

require "net/http"
require "openssl"

module RepoSetup
  # The port to the network: sends a POST with no body and returns the
  # answer. Every request has a time limit, so the script never waits on
  # the network forever.
  class HttpPost
    # The request got no answer. The message never names the address,
    # whose path may hold a secret.
    class Failed < StandardError; end

    # The answer to a POST: its HTTP `status` as an Integer, and its `body` as a String.
    Response = Data.define(:status, :body)

    # How many seconds a request may take to connect, write, and read, each, unless the
    # caller passes another.
    TIMEOUT_SECONDS = 30

    def initialize(timeout: TIMEOUT_SECONDS)
      @timeout = timeout
    end

    def call(uri, headers)
      answer = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: @timeout,
                                                   read_timeout: @timeout, write_timeout: @timeout) do |http|
        http.post(uri.request_uri, "", headers)
      end
      Response.new(status: answer.code.to_i, body: answer.body.to_s)
    rescue Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError,
           Net::ProtocolError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError => error
      raise Failed, "#{error.class}: #{error.message}"
    end
  end
end
