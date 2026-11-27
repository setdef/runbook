# frozen_string_literal: true

require "open3"
require_relative "config_error"

module ForumSetup
  # Gets the API key as the site config says: from the standard output of a
  # command, run with an argument array and no shell, or from a file that
  # only its owner can read. Never from the environment, which every child
  # process inherits. The key goes nowhere but the return value. `runner` is
  # the port to the operating system: it takes an argument array and returns
  # [standard output, success].
  class ApiKey
    DEFAULT_RUNNER = lambda do |argv|
      out, _err, status = Open3.capture3(*argv)
      [out, status.success?]
    rescue SystemCallError => error
      [error.message, false]
    end

    def initialize(site, runner: DEFAULT_RUNNER)
      @site = site
      @runner = runner
    end

    def value
      key = @site.key_file ? from_file : from_command
      raise ConfigError, "the API key is empty" if key.empty?

      key
    end

    private

    def from_file
      file = @site.key_file
      mode = File.stat(file).mode & 0o777
      unless (mode & 0o077).zero?
        raise ConfigError, format("%<file>s has mode %<mode>04o, so other users can read the API key. Run: chmod 600 %<file>s",
                                  file: file, mode: mode)
      end

      File.read(file).strip
    rescue SystemCallError => error
      raise ConfigError, "#{file}: #{error.message}"
    end

    def from_command
      out, ok = @runner.call(@site.key_command)
      raise ConfigError, "#{@site.key_command.first} could not give the API key" unless ok

      out.strip
    end
  end
end
