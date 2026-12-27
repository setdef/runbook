# frozen_string_literal: true

module RepoSetup
  # Reports each deploy key of a repository that may write and that the
  # project files don't account for. A deploy key doesn't end, and one that
  # may write can change the repository. It removes none, since only a person
  # knows what else holds the key. An account that GitHub won't show the keys
  # gets a "To do" line that says they weren't checked, which the audit prints
  # without calling it drift.
  class WriteKeys
    # `release_keys` is a ReleaseKeys.
    def initialize(name:, release_keys:, github:, report:)
      @name = name
      @release_keys = release_keys
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no keys.
    def call(repo)
      return if repo.empty?

      titles = @github.writable_deploy_key_titles(@name)
      return unreadable unless titles

      strays = titles.reject { |title| @release_keys.standing(@name, title) == :accounted }
      return @report.unchanged("no unexpected deploy key may write to #{@name}") if strays.empty?

      strays.each { |title| report(title) }
    end

    private

    def report(title)
      return unchecked(title) if @release_keys.standing(@name, title) == :unknown

      @report.todo("The deploy key #{title.inspect} may write to #{@name}, and no project file accounts for it. " \
                   "Unless something needs it, delete it in the repository's Settings, under Deploy keys. " \
                   "new_repo_setup.rb never removes a key.", drift: true)
    end

    def unchecked(title)
      @report.todo("Whether the deploy key #{title.inspect}, which may write to #{@name}, is accounted for was not " \
                   "checked, because no project file for #{@release_keys.publisher(@name, title)} was given.",
                   audit: true)
    end

    def unreadable
      @report.todo("The deploy keys of #{@name} were not checked, because GitHub did not let this account read them.",
                   audit: true)
    end
  end
end
