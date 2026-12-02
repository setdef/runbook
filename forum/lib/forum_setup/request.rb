# frozen_string_literal: true

require "uri"

module ForumSetup
  # One HTTP request to the forum. The API key lives in `headers` and nowhere
  # else, and `to_s` and `inspect` mask it, so printing a request never
  # prints the key.
  Request = Data.define(:verb, :url, :headers, :body) do
    # What `to_s` and `inspect` print in place of the API key.
    MASK = "********"

    def path = URI(url).request_uri

    def masked_headers
      headers.to_h { |name, value| [name, name.casecmp?("Api-Key") ? MASK : value] }
    end

    def to_s
      lines = ["#{verb} #{url}"]
      masked_headers.each { |name, value| lines << "  #{name}: #{value}" }
      lines << "  body: #{body}" if body
      lines.join("\n")
    end

    def inspect = "#<ForumSetup::Request #{verb} #{url}>"
  end
end
