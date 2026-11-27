# frozen_string_literal: true

module RepoSetup
  # The site config is missing, is not valid YAML, or does not say what the
  # script needs. Exit status 2.
  class ConfigError < StandardError; end
end
