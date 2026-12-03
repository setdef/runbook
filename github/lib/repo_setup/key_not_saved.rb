# frozen_string_literal: true

module RepoSetup
  # A GitHub App's private key could not be saved where the site file says.
  # The message says where and why, never the key.
  class KeyNotSaved < StandardError; end
end
