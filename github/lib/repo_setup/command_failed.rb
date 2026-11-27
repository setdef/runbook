# frozen_string_literal: true

module RepoSetup
  # A `gh` or `git` command failed, or GitHub's answer was not what the
  # setup expects. Exit status 1.
  class CommandFailed < StandardError; end
end
