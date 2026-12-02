# frozen_string_literal: true

require "shellwords"
require_relative "command_failed"

module RepoSetup
  # The local folder of a repository: a Git repository whose origin is the
  # GitHub repository, as an SSH address, or in any form that names the same
  # repository. A new folder starts on trunk. The branch of a folder that
  # exists is never renamed, only reported when it isn't trunk, and only when
  # `branch_checked` is true. From 1.0.0 on, work happens on trunk and stable
  # points at the latest release, so no one branch is right for the folder.
  class LocalRepository
    # The name of the branch a new folder starts on.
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
    # isn't trunk, with the command that gets the folder onto trunk: a switch
    # to the local trunk when there is one, a switch that creates it from
    # origin/trunk when only that exists, and a rename of the branch when
    # neither does. Changes nothing, and says
    # nothing when the folder isn't a Git repository, has no branch checked out,
    # or isn't one whose branch is checked.
    def check_branch
      return unless @branch_checked && git_repository?

      result = @runner.call(["git", "-C", @path, "branch", "--show-current"])
      return @report.todo("could not read the branch of #{@path}: #{result.stderr.strip}", drift: true) unless result.success?

      branch = result.stdout.strip
      return if branch.empty?
      return @report.unchanged("#{@path} is on the branch #{TRUNK}") if branch == TRUNK

      @report.todo("#{@path} is on the branch #{branch}, not #{TRUNK}. #{advice(branch)}", drift: true)
    end

    private

    def advice(branch)
      return "Switch to it: #{command('switch', TRUNK)}" if ref?("refs/heads/#{TRUNK}")
      return "Switch to it: #{command('switch', '--track', "origin/#{TRUNK}")}" if ref?("refs/remotes/origin/#{TRUNK}")

      "Rename it: #{command('branch', '-m', branch, TRUNK)}"
    end

    def command(*args) = Shellwords.join(["git", "-C", @path, *args])

    def ref?(name) = @runner.call(["git", "-C", @path, "rev-parse", "--verify", "--quiet", name]).success?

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
