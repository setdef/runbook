# frozen_string_literal: true

require "shellwords"
require_relative "command_failed"

module RepoSetup
  # The local folder of a repository: a Git repository whose origin is the
  # GitHub repository, as an SSH address, or in any form that names the same
  # repository. A new folder starts on trunk. The branch of a folder that
  # exists is never renamed, only reported when it isn't trunk, and only when
  # `branch_checked` is true. From 1.0.0 on, work happens on trunk and releases
  # on stable, so no one branch is right for the folder.
  class LocalRepository
    TRUNK = "trunk"

    def initialize(runner:, path:, name:, report:, branch_checked: true)
      @branch_checked = branch_checked
      @runner = runner
      @path = path
      @name = name
      @report = report
    end

    def call
      if git_repository?
        @report.unchanged("#{@path} is a Git repository")
        check_branch
        origin_of_existing
      else
        run(["init", "-b", TRUNK, @path], write: true)
        @report.changed("ran git init -b #{TRUNK} in #{@path}")
        add_origin
      end
    end

    # Reports, as a "To do" that counts as drift, a checked-out branch that
    # isn't trunk, with the command that renames it. Changes nothing, and says
    # nothing when the folder isn't a Git repository, has no branch checked out,
    # or isn't one whose branch is checked.
    def check_branch
      return unless @branch_checked && git_repository?

      result = @runner.call(["git", "-C", @path, "branch", "--show-current"])
      return @report.todo("could not read the branch of #{@path}: #{result.stderr.strip}", drift: true) unless result.success?

      branch = result.stdout.strip
      return if branch.empty?
      return @report.unchanged("#{@path} is on the branch #{TRUNK}") if branch == TRUNK

      rename = Shellwords.join(["git", "-C", @path, "branch", "-m", branch, TRUNK])
      @report.todo("#{@path} is on the branch #{branch}, not #{TRUNK}. Rename it: #{rename}", drift: true)
    end

    private

    def git_repository? = File.exist?(File.join(@path, ".git"))

    def origin_of_existing
      current = @runner.call(["git", "-C", @path, "remote", "get-url", "origin"])
      return add_origin unless current.success?
      return @report.unchanged("origin is #{current.stdout.strip}") if @name.remote?(current.stdout.strip)

      raise CommandFailed, "origin of #{@path} is #{current.stdout.strip}, not #{@name.ssh_url}; left alone"
    end

    def add_origin
      run(["-C", @path, "remote", "add", "origin", @name.ssh_url], write: true)
      @report.changed("set origin to #{@name.ssh_url}")
    end

    def run(args, write:)
      result = @runner.call(["git", *args], write: write)
      return if result.success?

      raise CommandFailed, "git #{args.first(3).join(' ')} failed: #{result.stderr.strip}"
    end
  end
end
