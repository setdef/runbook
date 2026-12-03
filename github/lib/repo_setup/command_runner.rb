# frozen_string_literal: true

require_relative "command_result"
require_relative "time_limit"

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
    # How long, in seconds, a command may run. `gh api --paginate` follows
    # one request per 100 items, so the limit is far past what a repository
    # with thousands of tags takes, and still ends a call that never answers.
    TIMEOUT = 600

    # How long, in seconds, to wait for the rest of a command's output once
    # it has ended, in case a process it started still holds the pipe.
    DRAIN = 1

    # `timeout` and `drain` are in seconds, as TIMEOUT and DRAIN are.
    def initialize(stdin: $stdin, timeout: TIMEOUT, drain: DRAIN)
      @stdin = stdin
      @timeout = timeout
      @limit = TimeLimit.new(timeout, drain: drain)
    end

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

      CommandResult.new(stdout: out, stderr: "#{err}#{argv.first} did not finish within #{@timeout} seconds, so the script stopped it\n",
                        success: false)
    ensure
      [out_reader, out_writer, err_reader, err_writer].each { |io| io&.close unless io&.closed? }
    end
  end
end
