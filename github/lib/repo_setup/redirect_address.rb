# frozen_string_literal: true

require "openssl"
require "uri"

module RepoSetup
  # The address that GitHub sends the browser to once a person creates the
  # App, which the person pastes back. It carries the code to exchange for
  # the App's private key, and the state this run sent with the manifest.
  # A state that differs means the address came from some other
  # registration, so the code is refused.
  class RedirectAddress
    # The pasted text is no such address. The message never holds the code.
    class Refused < StandardError; end

    def initialize(state)
      @state = state
    end

    # The code in `text`, or Refused.
    def code(text)
      query = parameters(text.to_s.strip)
      raise Refused, "that address has another state than this run's, so it comes from another registration" unless matching_state?(query["state"])

      code = query["code"].to_s
      code.empty? ? raise(Refused, "that address has no code") : code
    end

    private

    def parameters(text)
      uri = URI.parse(text)
      raise Refused, "that is not an address on https://github.com" unless uri.scheme == "https" && uri.host == "github.com"

      URI.decode_www_form(uri.query.to_s).to_h
    rescue URI::InvalidURIError, ArgumentError
      raise Refused, "that is not an address"
    end

    def matching_state?(state) = !state.nil? && OpenSSL.secure_compare(state, @state)
  end
end
