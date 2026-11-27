# frozen_string_literal: true

module ForumSetup
  # A config file is missing, unreadable, or lacks a value. Exit status 2.
  class ConfigError < StandardError; end
end
