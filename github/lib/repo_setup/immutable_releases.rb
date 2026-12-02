# frozen_string_literal: true

require_relative "command_failed"

module RepoSetup
  # Keeps GitHub's immutable releases on, so that once a release is published
  # nobody can change its assets or move or delete its tag. GitHub answers
  # "not found" to an account that isn't an admin of the repository whatever
  # the setting is, so such an account gets a "To do" line that says the
  # setting wasn't checked, which the audit prints without calling it drift.
  class ImmutableReleases
    # The place in the web interface to turn immutable releases on, for a person to follow
    # when the call that does it fails.
    STEP = "In the repository's Settings, under Releases, select \"Enable release immutability\"."

    def initialize(name:, github:, report:)
      @name = name
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case the setting is off.
    def call(repo)
      return enable if repo.empty?
      return unreadable unless repo.dig("permissions", "admin")

      enabled = @github.immutable_releases?(@name)
      return unreadable if enabled.nil?
      return @report.unchanged("immutable releases are on") if enabled

      enable
    end

    private

    def enable
      @github.enable_immutable_releases(@name)
      @report.changed("turned immutable releases on")
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{STEP}"
    end

    def unreadable
      @report.todo("Immutable releases were not checked, because only an admin of the repository can read the " \
                   "setting.", audit: true)
    end
  end
end
