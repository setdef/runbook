# frozen_string_literal: true

require "optparse"
require "shellwords"
require "stringio"
require_relative "audit"
require_relative "command_failed"
require_relative "command_runner"
require_relative "config_error"
require_relative "dry_run_runner"
require_relative "project_config"
require_relative "site_config"
require_relative "usage_error"
require_relative "user_path"

module RepoSetup
  # The audit's command line: reads the options, builds the objects, runs the
  # audit, and turns what goes wrong into a message on `err` and an exit
  # status. Every command runs through a runner that sends no write. `windows`
  # says whether the site file's folders may start with a drive letter, and
  # defaults to whether this system is Windows.
  class AuditCli
    # The exit status when nothing has drifted, and for `--help`.
    CLEAN = 0
    # The exit status when something has drifted, and when a command failed.
    DRIFTED = 1
    # The exit status when an option or a setting is wrong.
    USAGE = 2

    def initialize(argv, help:, default_config:, default_projects:, home: Dir.home, cwd: Dir.pwd, out: $stdout,
                   err: $stderr, runner: CommandRunner.new, windows: Gem.win_platform?)
      @argv = argv
      @help = help
      @default_config = default_config
      @default_projects = default_projects
      @home = home
      @paths = UserPath.new(home: home, cwd: cwd)
      @out = out
      @err = err
      @runner = runner
      @windows = windows
    end

    def run
      options = parse
      return CLEAN if options[:help]

      result = audit(options).call
      @out.puts result.lines
      result.drifted ? DRIFTED : CLEAN
    rescue OptionParser::ParseError, UsageError, ConfigError => error
      @err.puts "#{error.message}\nRun with --help for usage."
      USAGE
    rescue CommandFailed => error
      @err.puts error.message
      DRIFTED
    end

    private

    def parse
      options = { given: {}, help: false }
      rest = parser(options).parse(@argv)
      return options if options[:help]

      given = options[:given]
      options.merge(files: rest.empty? ? Dir[File.join(@default_projects, "*.yml")].sort : rest,
                    config: given.fetch("--config", @default_config), gh: Shellwords.split(given.fetch("--gh", "gh")))
    end

    def parser(options)
      OptionParser.new do |o|
        o.on("--config FILE") { |file| options[:given]["--config"] = @paths.resolve(file) }
        o.on("--gh COMMAND") { |command| options[:given]["--gh"] = command }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
    end

    def audit(options)
      raise UsageError, "no project files: give some, or put them in #{@default_projects}" if options[:files].empty?

      config = SiteConfig.load(options[:config], windows: @windows)
      Audit.new(projects: options[:files].map { |file| ProjectConfig.load(file) },
                config: config, config_file: options[:config], gh: options[:gh], home: @home,
                options: options[:given].to_a.flatten,
                runner: DryRunRunner.new(@runner, StringIO.new))
    end
  end
end
