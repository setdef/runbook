# frozen_string_literal: true

require "open3"
require_relative "command_result"

module RepoSetup
  # The port to the operating system: runs an argument array, with no shell,
  # and returns a CommandResult. `write` says whether the command changes
  # anything; it matters to the runners that wrap this one.
  class CommandRunner
    def call(argv, stdin: nil, write: false) # rubocop:disable Lint/UnusedMethodArgument
      out, err, status = Open3.capture3(*argv, stdin_data: stdin.to_s)
      CommandResult.new(stdout: out, stderr: err, success: status.success?)
    rescue SystemCallError => error
      CommandResult.new(stdout: "", stderr: "#{argv.first}: #{error.message}\n", success: false)
    end
  end
end
