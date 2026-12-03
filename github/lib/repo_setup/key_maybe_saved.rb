# frozen_string_literal: true

module RepoSetup
  # Saving a GitHub App's private key failed, but the place it goes holds
  # something now, which may be the key: the person has to check it before
  # trusting it or generating a new key. The message says how, never the key.
  class KeyMaybeSaved < StandardError; end
end
