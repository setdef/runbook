# frozen_string_literal: true

require "optparse"
require "rbconfig"
require "securerandom"
require "tmpdir"
require_relative "app_manifest"
require_relative "app_registration"
require_relative "command_failed"
require_relative "http_post"
require_relative "key_file"
require_relative "manifest_conversion"
require_relative "opener"
require_relative "report"
require_relative "terminal"
require_relative "usage_error"
require_relative "user_path"

module RepoSetup
  # The command line of register_app.rb: reads the options, builds the
  # objects, registers the App or previews it, and turns what goes wrong into
  # a message on `err` and an exit status. Prompts and progress go to `err`
  # and the report to `out`, so the report can be saved apart. `opener`,
  # `http`, `new_state`, `tmpdir`, and `windows` are the ports to the system
  # and default to the real ones.
  class RegisterAppCli
    SUCCESS = 0
    COMMAND_FAILED = 1
    USAGE = 2

    def initialize(argv, help:, home: Dir.home, cwd: Dir.pwd, out: $stdout, err: $stderr, input: $stdin,
                   opener: Opener.for(RbConfig::CONFIG["host_os"]), http: HttpPost.new,
                   new_state: -> { SecureRandom.urlsafe_base64(32) }, tmpdir: Dir.tmpdir, windows: Gem.win_platform?)
      @argv = argv
      @help = help
      @paths = UserPath.new(home: home, cwd: cwd)
      @out = out
      @err = err
      @terminal = Terminal.new(input: input, output: err)
      @ports = { opener: opener, new_state: new_state, tmpdir: tmpdir }
      @windows = windows
      @http = http
    end

    def run
      options = parse
      return SUCCESS if options[:help]

      registration = registration(options)
      options[:dry_run] ? registration.preview : registration.call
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
      options = { org: "setdef", dry_run: false, help: false }
      rest = parser(options).parse(@argv)
      return options if options[:help]
      raise UsageError, "register_app.rb takes no arguments, only options: #{rest.join(' ')}" unless rest.empty?
      raise OptionParser::MissingArgument, "--key-file" unless options[:key_file]

      options
    end

    def parser(options)
      OptionParser.new do |o|
        o.on("--org ORG") { |org| options[:org] = org }
        o.on("--name NAME") { |name| options[:name] = name }
        o.on("--key-file FILE") { |file| options[:key_file] = @paths.resolve(file) }
        o.on("-n", "--dry-run") { options[:dry_run] = true }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
    end

    def registration(options)
      manifest = options[:name] ? AppManifest.new(org: options[:org], name: options[:name]) : AppManifest.new(org: options[:org])
      key_store = KeyFile.new(options[:key_file], err: @err, windows: @windows)
      AppRegistration.new(manifest: manifest, key_store: key_store, terminal: @terminal,
                          conversion: ManifestConversion.new(http: @http, log: @err),
                          report: Report.new(dry_run: options[:dry_run]), out: @out, **@ports)
    end
  end
end
