# frozen_string_literal: true

require "shellwords"

module RepoSetup
  # Says on `err` what a command that changes something is about to do, then
  # runs it through `inner`.
  class LoggingRunner
    def initialize(inner, err)
      @inner = inner
      @err = err
    end

    def call(argv, stdin: nil, write: false)
      @err.puts "About to run: #{Shellwords.join(argv)}" if write
      @inner.call(argv, stdin: stdin, write: write)
    end
  end
end
