# frozen_string_literal: true

require "shellwords"
require_relative "command_result"

module RepoSetup
  # Runs the commands that only read, through `inner`. For a command that
  # changes something it prints the command, and its input, on `out`, runs
  # nothing, and reports success.
  class DryRunRunner
    def initialize(inner, out)
      @inner = inner
      @out = out
    end

    def call(argv, stdin: nil, write: false)
      return @inner.call(argv, stdin: stdin, write: write) unless write

      @out.puts "Would run: #{Shellwords.join(argv)}"
      @out.puts "  input: #{stdin}" if stdin
      CommandResult.new(stdout: "", stderr: "", success: true)
    end
  end
end
