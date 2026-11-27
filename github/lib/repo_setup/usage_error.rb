# frozen_string_literal: true

module RepoSetup
  # The command line asks for something that can't be done. Exit status 2.
  class UsageError < StandardError; end
end
