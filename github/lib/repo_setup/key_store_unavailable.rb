# frozen_string_literal: true

module RepoSetup
  # The place where a GitHub App's private key goes can't take it now, but
  # may on another try, such as once the person has signed in to 1Password
  # again. The message says why, never the key.
  class KeyStoreUnavailable < StandardError; end
end
