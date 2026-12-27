# frozen_string_literal: true

require_relative "repository_name"

module RepoSetup
  # Says whether the tap and the bucket that a project's releases go to exist.
  # Each has to exist before `cutter connect` runs, which otherwise makes it
  # without the settings every repository of the owner shares, and leaves one
  # that is there as it is. The line is no drift, so the audit doesn't print
  # it. A tap or bucket with a project file is drift when the audit reads that
  # file and finds no repository.
  class PackageRepositories
    # `repositories` are the PackageRepository values the project's file declares.
    def initialize(name:, repositories:, github:, report:)
      @name = name
      @repositories = repositories
      @github = github
      @report = report
    end

    def call
      @repositories.each { |package| check(package) }
    end

    private

    def check(package)
      found = RepositoryName.new(owner: @name.owner, name: package.repository)
      return @report.unchanged("the #{package.kind} #{found} exists") if @github.repository(found)

      @report.todo("The #{package.kind} #{found} doesn't exist. It has to exist before cutter connect " \
                   "#{package.channel} runs, which would otherwise make one without the shared settings. Set it up " \
                   "first, with this script and a project file for it.")
    end
  end
end
