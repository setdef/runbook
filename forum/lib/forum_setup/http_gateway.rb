# frozen_string_literal: true

require "net/http"
require "openssl"
require_relative "request_failed"
require_relative "response"

module ForumSetup
  # The port to the network: takes a Request, returns a Response. Every
  # request has a time limit.
  class HttpGateway
    # How many seconds a request may take to connect, write, and read, each.
    TIMEOUT_SECONDS = 30

    def call(request)
      uri = URI(request.url)
      http_request = Net::HTTP.const_get(request.verb.capitalize).new(uri.request_uri, request.headers)
      http_request.body = request.body if request.body
      http_response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                      open_timeout: TIMEOUT_SECONDS, read_timeout: TIMEOUT_SECONDS,
                                      write_timeout: TIMEOUT_SECONDS) { |http| http.request(http_request) }
      Response.new(status: http_response.code.to_i, body: http_response.body.to_s)
    rescue Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError => error
      raise RequestFailed, "#{request.verb} #{request.url}: #{error.class}: #{error.message}"
    end
  end
end
