# frozen_string_literal: true

require "optparse"
require "shellwords"
require_relative "command_failed"
require_relative "command_runner"
require_relative "dry_run_runner"
require_relative "github"
require_relative "logging_runner"
require_relative "report"
require_relative "repository_name"
require_relative "repository_setup"
require_relative "usage_error"

module RepoSetup
  # The command line: reads the options, builds the objects, runs the setup,
  # and turns what goes wrong into a message on `err` and an exit status.
  # `runner` is the port to the operating system and defaults to the real one.
  class Cli
    SUCCESS = 0
    COMMAND_FAILED = 1
    USAGE = 2

    def initialize(argv, help:, home: Dir.home, out: $stdout, err: $stderr, runner: CommandRunner.new)
      @argv = argv
      @help = help
      @home = home
      @out = out
      @err = err
      @runner = runner
    end

    def run
      options = parse
      return SUCCESS if options[:help]

      @out.puts setup(options).call
      SUCCESS
    rescue OptionParser::ParseError, UsageError => error
      @err.puts "#{error.message}\nRun with --help for usage."
      USAGE
    rescue CommandFailed => error
      @err.puts error.message
      COMMAND_FAILED
    end

    private

    def parse
      options = { gh: ["gh"], dry_run: false, help: false }
      rest = parser(options).parse(@argv)
      return options if options[:help]
      raise OptionParser::MissingArgument, "a repository name, ORG/NAME" unless rest.size == 1

      options.merge(name: RepositoryName.parse(rest.first))
    end

    def parser(options)
      OptionParser.new do |o|
        o.on("--public") { visibility(options, "public") }
        o.on("--private") { visibility(options, "private") }
        o.on("--description TEXT") { |text| options[:description] = text }
        o.on("--path DIR") { |dir| options[:path] = File.expand_path(dir, @home) }
        o.on("--gh COMMAND") { |command| options[:gh] = Shellwords.split(command) }
        o.on("--discussions STATE", %w[on off]) { |state| options[:discussions] = state == "on" }
        o.on("-n", "--dry-run") { options[:dry_run] = true }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
    end

    def visibility(options, value)
      raise UsageError, "give --public or --private, not both" if options[:visibility]

      options[:visibility] = value
    end

    def setup(options)
      runner = options[:dry_run] ? DryRunRunner.new(@runner, @out) : LoggingRunner.new(@runner, @err)
      name = options[:name]
      RepositorySetup.new(
        name: name, github: Github.new(runner: runner, gh: options[:gh]), runner: runner,
        path: options.fetch(:path) { File.join(@home, "Developer", name.owner, name.name) },
        report: Report.new(dry_run: options[:dry_run]), visibility: options[:visibility],
        description: options[:description], discussions: options[:discussions]
      )
    end
  end
end
