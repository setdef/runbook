# frozen_string_literal: true

require "optparse"
require_relative "api_key"
require_relative "category_setup"
require_relative "config_error"
require_relative "discourse"
require_relative "dry_run_gateway"
require_relative "github_repository"
require_relative "http_gateway"
require_relative "project_config"
require_relative "report"
require_relative "request_failed"
require_relative "site_config"

module ForumSetup
  # The command line: reads the options, builds the objects, runs the setup,
  # and turns what goes wrong into a message on `err` and an exit status.
  # `gateway` is the port to the forum, and `key_runner` the port that runs
  # the key command; both default to the real ones. `windows` says whether
  # this system is Windows, where a key file's mode means nothing, and
  # `key_stat` is the port that reads that mode, as ApiKey describes.
  class Cli
    # The exit status of a run that did what was asked, and of `--help`.
    SUCCESS = 0
    # The exit status when the forum or GitHub answered a request with an error,
    # or with an answer the setup couldn't read.
    REQUEST_FAILED = 1
    # The exit status when an option or a setting is wrong.
    USAGE = 2

    def initialize(argv, default_site:, help:, home: Dir.home, cwd: Dir.pwd,
                   out: $stdout, err: $stderr, gateway: HttpGateway.new, key_runner: ApiKey::DEFAULT_RUNNER,
                   github_gateway: HttpGateway.new, windows: Gem.win_platform?, key_stat: File.method(:stat))
      @argv = argv
      @default_site = default_site
      @help = help
      @home = home
      @cwd = cwd
      @out = out
      @err = err
      @gateway = gateway
      @key_runner = key_runner
      @github_gateway = github_gateway
      @windows = windows
      @key_stat = key_stat
    end

    def run
      options = parse
      return SUCCESS if options[:help]

      project = ProjectConfig.load(options[:project])
      report = Report.new(dry_run: options[:dry_run])
      setup(options, project, report).call
      report_github_repository(project, options[:project], report)
      @out.puts report
      SUCCESS
    rescue OptionParser::ParseError, ConfigError => error
      @err.puts "#{error.message}\nRun with --help for usage."
      USAGE
    rescue RequestFailed, KeyError => error
      @err.puts error.is_a?(KeyError) ? "Unexpected answer from the forum: #{error.message}" : error.message
      REQUEST_FAILED
    end

    private

    def parse
      options = { site: @default_site, dry_run: false, help: false }
      parser = OptionParser.new do |o|
        o.on("--site FILE") { |file| options[:site] = resolve(file) }
        o.on("-n", "--dry-run") { options[:dry_run] = true }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
      rest = parser.parse(@argv)
      return options if options[:help]
      raise OptionParser::MissingArgument, "a project file" unless rest.size == 1

      options.merge(project: rest.first)
    end

    # A path that starts with "~/" is taken from the home folder, a relative
    # path from the current folder.
    def resolve(file)
      file.start_with?("~/") ? File.join(@home, file.delete_prefix("~/")) : File.expand_path(file, @cwd)
    end

    def setup(options, project, report)
      site = SiteConfig.load(options[:site])
      key = ApiKey.new(site, runner: @key_runner, windows: @windows, err: @err, stat: @key_stat).value
      gateway = options[:dry_run] ? DryRunGateway.new(@out) : @gateway
      discourse = Discourse.new(site: site, api_key: key, gateway: gateway, log: @err)
      CategorySetup.new(site: site, project: project, discourse: discourse, report: report)
    end

    # Asks GitHub whether the repository the project file declares exists, to
    # report it. The answer changes nothing and fails nothing.
    def report_github_repository(project, project_file, report)
      return unless project.github_repository

      repository = GithubRepository.new(project.github_repository, gateway: @github_gateway,
                                        project_file: File.expand_path(project_file, @cwd), log: @err)
      line = repository.to_do
      report.todo(line) if line
    end
  end
end
