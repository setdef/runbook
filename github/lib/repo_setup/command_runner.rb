# frozen_string_literal: true

require_relative "command_result"
require_relative "../../../shared/lib/runbook/time_limit"

module RepoSetup
  # The port to the operating system: runs an argument array, with no shell,
  # and returns a CommandResult. `write` says whether the command changes
  # anything; it matters to the runners that wrap this one.
  #
  # The command gets the caller's own standard input, never a pipe, so that a
  # command which insists on a terminal (the maintainer's `gh` refuses a caller
  # with no terminal on standard input or output) sees the person's terminal.
  # Standard output and standard error are captured apart.
  #
  # A command that runs past its time limit is killed, and its result is a
  # failure whose standard error says which command ran how long, so no
  # script waits forever on a network call that hangs.
  class CommandRunner
    # How long, in seconds, a command may run. A call that never answers
    # holds the script for this long, so the limit is low. A `gh api
    # --paginate` with `per_page=100` makes one request for each 100 items,
    # so a repository with thousands of tags takes tens of requests, which
    # finish well inside the limit.
    TIMEOUT = 180

    # `timeout` and `drain` are in seconds, as TIMEOUT and Runbook::TimeLimit::DRAIN are.
    def initialize(stdin: $stdin, timeout: TIMEOUT, drain: Runbook::TimeLimit::DRAIN)
      @stdin = stdin
      @limit = Runbook::TimeLimit.new(timeout, drain: drain)
    end

    # Runs `argv`, an array of arguments, and returns a CommandResult with
    # what it wrote on standard output and standard error and whether it
    # succeeded. A command that can't start, or that runs past its time
    # limit, gives a failed result whose standard error says why. `write`
    # says whether the command changes anything; this runner runs it the
    # same either way, and the runners that wrap this one read it.
    def call(argv, write: false) # rubocop:disable Lint/UnusedMethodArgument
      run(argv)
    rescue SystemCallError => error
      CommandResult.new(stdout: "", stderr: "#{argv.first}: #{error.message}\n", success: false)
    end

    private

    def run(argv)
      out_reader, out_writer = IO.pipe
      err_reader, err_writer = IO.pipe
      pid = Process.spawn(*argv, in: @stdin, out: out_writer, err: err_writer)
      [out_writer, err_writer].each(&:close)
      out = +""
      err = +""
      status = @limit.wait(pid, [@limit.read(out_reader, out), @limit.read(err_reader, err)])
      return CommandResult.new(stdout: out, stderr: err, success: status.success?) if status

      CommandResult.new(stdout: out, stderr: "#{err}#{@limit.expired(argv.first)}\n", success: false)
    ensure
      [out_reader, out_writer, err_reader, err_writer].each { |io| io&.close unless io&.closed? }
    end
  end
end
