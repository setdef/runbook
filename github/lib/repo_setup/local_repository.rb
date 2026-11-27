# frozen_string_literal: true

require_relative "command_failed"

module RepoSetup
  # The local folder of a repository: a Git repository whose branch is
  # trunk and whose origin is the GitHub repository's HTTPS URL.
  class LocalRepository
    def initialize(runner:, path:, url:, report:)
      @runner = runner
      @path = path
      @url = url
      @report = report
    end

    def call
      if File.exist?(File.join(@path, ".git"))
        @report.unchanged("#{@path} is a Git repository")
        origin_of_existing
      else
        run(["init", "-b", "trunk", @path], write: true)
        @report.changed("ran git init -b trunk in #{@path}")
        add_origin
      end
    end

    private

    def origin_of_existing
      current = @runner.call(["git", "-C", @path, "remote", "get-url", "origin"])
      return add_origin unless current.success?
      return @report.unchanged("origin is #{@url}") if current.stdout.strip == @url

      raise CommandFailed, "origin of #{@path} is #{current.stdout.strip}, not #{@url}; left alone"
    end

    def add_origin
      run(["-C", @path, "remote", "add", "origin", @url], write: true)
      @report.changed("set origin to #{@url}")
    end

    def run(args, write:)
      result = @runner.call(["git", *args], write: write)
      return if result.success?

      raise CommandFailed, "git #{args.first(3).join(' ')} failed: #{result.stderr.strip}"
    end
  end
end
