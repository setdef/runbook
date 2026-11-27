# frozen_string_literal: true

require "open3"
require_relative "config_error"

module ForumSetup
  # Gets the API key as the site config says: from the output of a command,
  # run with an argument array and no shell, or from an environment variable.
  # The key goes nowhere but the return value. `runner` is the port to the
  # operating system: it takes an argument array and returns
  # [standard output, success].
  class ApiKey
    DEFAULT_RUNNER = lambda do |argv|
      out, _err, status = Open3.capture3(*argv)
      [out, status.success?]
    rescue SystemCallError => error
      [error.message, false]
    end

    def initialize(site, env: ENV, runner: DEFAULT_RUNNER)
      @site = site
      @env = env
      @runner = runner
    end

    def value
      key = @site.key_env ? from_env : from_command
      raise ConfigError, "the API key is empty" if key.empty?

      key
    end

    private

    def from_env
      @env.fetch(@site.key_env) do
        raise ConfigError, "environment variable #{@site.key_env} is not set"
      end.strip
    end

    def from_command
      out, ok = @runner.call(@site.key_command)
      raise ConfigError, "#{@site.key_command.first} could not give the API key" unless ok

      out.strip
    end
  end
end
