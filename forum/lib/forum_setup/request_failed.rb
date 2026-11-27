# frozen_string_literal: true

module ForumSetup
  # A request got no answer, or an answer other than success. Exit status 1.
  class RequestFailed < StandardError; end
end
