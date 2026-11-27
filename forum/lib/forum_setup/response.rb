# frozen_string_literal: true

require "json"

module ForumSetup
  # The answer to a Request: an HTTP status and the body text.
  Response = Data.define(:status, :body) do
    def success? = (200..299).cover?(status)

    def json
      JSON.parse(body)
    rescue JSON::ParserError
      {}
    end

    # Discourse's `errors` array, or the start of the body when it has none.
    def error_messages
      errors = json["errors"] if json.is_a?(Hash)
      return Array(errors).map(&:to_s) if errors && !Array(errors).empty?

      text = body.to_s.strip[0, 200]
      text.empty? ? [] : [text]
    end
  end
end
