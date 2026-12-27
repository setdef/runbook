# frozen_string_literal: true

require "optparse"
require "shellwords"
require_relative "app_key"
require_relative "collaborator_roles"
require_relative "command_failed"
require_relative "command_runner"
require_relative "config_error"
require_relative "cutter_app"
require_relative "dry_run_runner"
require_relative "forum"
require_relative "github"
require_relative "logging_runner"
require_relative "report"
require_relative "project_config"
require_relative "release_keys"
require_relative "repository_setup"
require_relative "site_config"
require_relative "usage_error"
require_relative "user_path"
require_relative "write_keys"

module RepoSetup
  # The command line: reads the options, builds the objects, runs the setup,
  # and turns what goes wrong into a message on `err` and an exit status.
  # `runner` is the port to the operating system and defaults to the real one;
  # `windows` says whether the site file's folders may start with a drive
  # letter, and defaults to whether this system is Windows.
  class Cli
    # The exit status of a run that did what was asked, and of `--help`.
    SUCCESS = 0
    # The exit status when a command or a GitHub call failed.
    COMMAND_FAILED = 1
    # The exit status when an option or a setting is wrong.
    USAGE = 2

    def initialize(argv, help:, default_config:, home: Dir.home, cwd: Dir.pwd, out: $stdout,
                   err: $stderr, runner: CommandRunner.new, windows: Gem.win_platform?)
      @argv = argv
      @help = help
      @default_config = default_config
      @home = home
      @paths = UserPath.new(home: home, cwd: cwd)
      @out = out
      @err = err
      @runner = runner
      @windows = windows
    end

    def run
      options = parse
      return SUCCESS if options[:help]

      @out.puts setup(options).call
      SUCCESS
    rescue OptionParser::ParseError, UsageError, ConfigError => error
      @err.puts "#{error.message}\nRun with --help for usage."
      USAGE
    rescue CommandFailed => error
      @err.puts error.message
      COMMAND_FAILED
    end

    private

    def parse
      options = { given: {}, dry_run: false, help: false }
      rest = parser(options).parse(@argv)
      return options if options[:help]
      raise OptionParser::MissingArgument, "a project file" unless rest.size == 1

      given = options[:given]
      options.merge(project: rest.first, config: given.fetch("--config", @default_config), path: given["--path"],
                    gh: Shellwords.split(given.fetch("--gh", "gh")))
    end

    def parser(options)
      OptionParser.new do |o|
        o.on("--path DIR") { |dir| options[:given]["--path"] = @paths.resolve(dir) }
        o.on("--gh COMMAND") { |command| options[:given]["--gh"] = command }
        o.on("--config FILE") { |file| options[:given]["--config"] = @paths.resolve(file) }
        o.on("-n", "--dry-run") { options[:dry_run] = true }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
    end

    def setup(options)
      config = SiteConfig.load(options[:config], windows: @windows)
      project = ProjectConfig.load(options[:project])
      runner = options[:dry_run] ? DryRunRunner.new(@runner, @out) : LoggingRunner.new(@runner, @err)
      name = project.repository
      github = Github.new(runner: runner, gh: options[:gh])
      report = Report.new(dry_run: options[:dry_run])
      RepositorySetup.new(
        project: project, github: github, runner: runner, report: report,
        path: options[:path] || local_folder(config, name, options[:config]), options: options[:given].to_a.flatten,
        roles: CollaboratorRoles.new(name: name, github: github, wanted: config.collaborators, report: report),
        forum: config.forum_url && Forum.new(runner: runner, url: config.forum_url, log: @err),
        cutter_app: cutter_app(project, config, options[:config], github: github, report: report),
        write_keys: write_keys(project, github: github, report: report), log: @err
      )
    end

    # The settings Cutter's GitHub App needs, for a project whose file asks
    # for them, and nil for any other. Only such a project's run reads
    # `app_id` and `app_key` in the site file.
    def cutter_app(project, config, config_file, github:, report:)
      return unless project.cutter_app

      app_id = config.cutter_app_id(config_file, project.file)
      key = AppKey.at(config.cutter_app_key(config_file, project.file), paths: @paths, runner: @runner, log: @err)
      CutterApp.new(name: project.repository, app_id: app_id, github: github, report: report, key: key)
    end

    # The check of the repository's deploy keys, for a project whose releases
    # go to a tap or a bucket, and nil for any other.
    def write_keys(project, github:, report:)
      return if project.package_repositories.empty?

      WriteKeys.new(name: project.repository, release_keys: ReleaseKeys.new([project]), github: github, report: report)
    end

    def local_folder(config, name, config_file)
      config.local_folder(name, home: @home) ||
        raise(UsageError, "no local folder for #{name} in #{config_file}, and no --path given")
    end
  end
end
