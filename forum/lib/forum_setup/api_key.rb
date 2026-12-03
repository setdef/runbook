# frozen_string_literal: true

require_relative "../../../shared/lib/runbook/time_limit"
require_relative "config_error"

module ForumSetup
  # Gets the API key as the site config says: from the standard output of a
  # command, run with an argument array and no shell, or from a file that
  # only its owner can read. Never from the environment, which every child
  # process inherits. The key goes nowhere but the return value. `runner` is
  # the port to the operating system: it takes an argument array and returns
  # [standard output, success], or raises a ConfigError when the command runs
  # past its time limit. `stat` is the port to the file system: it takes
  # a path and returns an object with its `mode`. Ruby on Windows doesn't apply
  # a file's mode, so where `windows` is true the file is read whatever its
  # mode, and a warning on `err` says where to keep it.
  class ApiKey
    # How long, in seconds, the default runner lets a command run. Long
    # enough for the person to approve 1Password's prompt to unlock, short
    # enough that no run waits forever.
    TIMEOUT = 120

    # The default runner gives the command the caller's own standard input,
    # never a pipe, so that `op` can ask the person to sign in at their
    # terminal. Its standard output is captured; its standard error goes to
    # the caller's, where the person can read it. A command that runs past
    # `timeout` seconds is killed, and the runner raises a ConfigError that
    # says which command ran past how long, and nothing the command wrote,
    # since that is the key.
    def self.default_runner(stdin = $stdin, timeout: TIMEOUT)
      limit = Runbook::TimeLimit.new(timeout)
      lambda do |argv|
        out_reader, out_writer = IO.pipe
        pid = Process.spawn(*argv, in: stdin, out: out_writer)
        out_writer.close
        out = +""
        status = limit.wait(pid, [limit.read(out_reader, out)])
        raise ConfigError, limit.expired(argv.first) unless status

        [out, status.success?]
      rescue SystemCallError => error
        [error.message, false]
      ensure
        [out_reader, out_writer].each { |io| io&.close unless io&.closed? }
      end
    end

    # The runner an ApiKey uses when the caller passes none: the one that
    # `default_runner` builds, which runs the command on the caller's terminal.
    DEFAULT_RUNNER = default_runner

    def initialize(site, runner: DEFAULT_RUNNER, windows: Gem.win_platform?, err: $stderr, stat: File.method(:stat))
      @site = site
      @runner = runner
      @windows = windows
      @err = err
      @stat = stat
    end

    def value
      key = @site.key_file ? from_file : from_command
      raise ConfigError, "the API key is empty" if key.empty?

      key
    end

    private

    def from_file
      file = @site.key_file
      check_mode(file) unless @windows
      key = File.read(file).strip
      warn_about(file) if @windows
      key
    rescue SystemCallError => error
      raise ConfigError, "#{file}: #{error.message}"
    end

    def check_mode(file)
      mode = @stat.call(file).mode & 0o777
      return if (mode & 0o077).zero?

      raise ConfigError, format("%<file>s has mode %<mode>04o, so other users can read the API key. Run: chmod 600 %<file>s",
                                file: file, mode: mode)
    end

    # A file in a folder under the user folder takes that folder's permissions, which only the user, the
    # administrators, and the system have by default.
    def warn_about(file)
      @err.puts "#{file} holds the API key, and this script can't check who may read it on Windows, since Ruby doesn't " \
                "apply a file's mode there. Keep it in a folder under your user folder, which only you, the " \
                "administrators, and the system can open by default."
    end

    def from_command
      out, ok = @runner.call(@site.key_command)
      raise ConfigError, "#{@site.key_command.first} could not give the API key" unless ok

      out.strip
    end
  end
end
