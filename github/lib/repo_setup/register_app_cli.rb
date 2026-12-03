# frozen_string_literal: true

require "optparse"
require "rbconfig"
require "securerandom"
require "shellwords"
require "tmpdir"
require_relative "app_manifest"
require_relative "app_registration"
require_relative "command_failed"
require_relative "config_error"
require_relative "http_post"
require_relative "key_file"
require_relative "manifest_conversion"
require_relative "one_password_item"
require_relative "op_command"
require_relative "op_reference"
require_relative "opener"
require_relative "report"
require_relative "site_config"
require_relative "terminal"
require_relative "usage_error"
require_relative "user_path"

module RepoSetup
  # The command line of register_app.rb: reads the options, builds the
  # objects, registers the App or previews it, and turns what goes wrong into
  # a message on `err` and an exit status. Prompts and progress go to `err`
  # and the report to `out`, so the report can be saved apart. The site file,
  # `default_config` unless --config names another, says under `app_key`
  # where the private key goes. `opener`, `http`, `op`, `new_state`,
  # `tmpdir`, and `windows` are the ports to the system and default to the
  # real ones; `op` takes the argument array that starts the 1Password CLI
  # and returns an OpCommand.
  class RegisterAppCli
    SUCCESS = 0
    COMMAND_FAILED = 1
    USAGE = 2

    def initialize(argv, help:, default_config:, home: Dir.home, cwd: Dir.pwd, out: $stdout, err: $stderr, input: $stdin,
                   opener: Opener.for(RbConfig::CONFIG["host_os"]), http: HttpPost.new, op: ->(command) { OpCommand.new(command) },
                   new_state: -> { SecureRandom.urlsafe_base64(32) }, tmpdir: Dir.tmpdir, windows: Gem.win_platform?)
      @argv = argv
      @help = help
      @default_config = default_config
      @op = op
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
    rescue OptionParser::ParseError, UsageError, ConfigError => error
      @err.puts "#{error.message}\nRun with --help for usage."
      USAGE
    rescue CommandFailed => error
      @err.puts error.message
      COMMAND_FAILED
    end

    private

    def parse
      options = { org: "setdef", config: @default_config, op: ["op"], dry_run: false, help: false }
      rest = parser(options).parse(@argv)
      return options if options[:help]
      raise UsageError, "register_app.rb takes no arguments, only options: #{rest.join(' ')}" unless rest.empty?

      options
    end

    def parser(options)
      OptionParser.new do |o|
        o.on("--org ORG") { |org| options[:org] = org }
        o.on("--name NAME") { |name| options[:name] = name }
        o.on("--config FILE") { |file| options[:config] = @paths.resolve(file) }
        o.on("--op COMMAND") { |command| options[:op] = op_command(command) }
        o.on("-n", "--dry-run") { options[:dry_run] = true }
        o.on("-h", "--help") do
          options[:help] = true
          @out.puts @help
        end
      end
    end

    def op_command(command)
      words = Shellwords.split(command)
      raise UsageError, "--op needs a command, such as op or /usr/local/bin/op" if words.empty?

      words
    end

    def registration(options)
      manifest = options[:name] ? AppManifest.new(org: options[:org], name: options[:name]) : AppManifest.new(org: options[:org])
      key_store = key_store(options)
      AppRegistration.new(manifest: manifest, key_store: key_store, terminal: @terminal,
                          conversion: ManifestConversion.new(http: @http, log: @err),
                          report: Report.new(dry_run: options[:dry_run]), out: @out, **@ports)
    end

    # Where the site file says the key goes: a 1Password item, or a file.
    def key_store(options)
      source = SiteConfig.load(options[:config], windows: @windows).key_source(options[:config])
      unless source
        raise UsageError, "#{options[:config]} has no app_key: add app_key, with op_reference or file, as github.example.yml shows"
      end
      return KeyFile.new(@paths.resolve(source.file), err: @err, windows: @windows) if source.file

      OnePasswordItem.new(OpReference.parse(source.op_reference), op: @op.call(options[:op]), log: @err)
    end
  end
end
