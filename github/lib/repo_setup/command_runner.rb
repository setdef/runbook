# frozen_string_literal: true

require_relative "command_result"
require_relative "../../../shared/lib/runbook/time_limit"

module RepoSetup
  # The port to the operating system: runs an argument array, with no shell,
  # and returns a CommandResult. `write` says whether the command changes
  # anything; it matters to the runners that wrap this one.
  #
  # A command, such as `gh`, may behave differently, or refuse to run, when
  # neither its standard input nor its standard output is a terminal. So the
  # command gets the caller's standard input, never a pipe, and its standard
  # output is captured. When a call gives the command input of its own, the
  # runner sends it on a pipe, and the command gets the caller's standard
  # output in place of a captured pipe, so that it still has the person's
  # terminal on one end; its CommandResult then has no standard output.
  # Standard error is always captured, apart from standard output.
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

    # `stdin` and `stdout` are the caller's, as IOs with a file descriptor.
    # `timeout` and `drain` are in seconds, as TIMEOUT and Runbook::TimeLimit::DRAIN are.
    def initialize(stdin: $stdin, stdout: $stdout, timeout: TIMEOUT, drain: Runbook::TimeLimit::DRAIN)
      @stdin = stdin
      @stdout = stdout
      @limit = Runbook::TimeLimit.new(timeout, drain: drain)
    end

    # Runs `argv`, an array of arguments, and returns a CommandResult with
    # what it wrote on standard output and standard error and whether it
    # succeeded. A command that can't start, or that runs past its time
    # limit, gives a failed result whose standard error says why. `write`
    # says whether the command changes anything; this runner runs it the
    # same either way, and the runners that wrap this one read it.
    #
    # `input`, when given, is what the command gets on standard input in
    # place of the caller's: an object whose `read` returns the bytes, as an
    # IO's does, such as a secret that no argument may carry. It is read just
    # before the command starts, never when the command doesn't run, and
    # whatever its `read` raises reaches the caller. The command may read
    # none of it. A command given input writes its standard output to the
    # caller's, after what the caller has already written there, so the
    # result's `stdout` is empty.
    def call(argv, write: false, input: nil) # rubocop:disable Lint/UnusedMethodArgument
      run(argv, input&.read)
    rescue SystemCallError => error
      CommandResult.new(stdout: "", stderr: "#{argv.first}: #{error.message}\n", success: false)
    end

    private

    def run(argv, data)
      out_reader, out_writer = IO.pipe unless data
      err_reader, err_writer = IO.pipe
      in_reader, in_writer = IO.pipe if data
      @stdout.flush unless out_writer
      pid = Process.spawn(*argv, in: in_reader || @stdin, out: out_writer || @stdout, err: err_writer)
      [out_writer, err_writer, in_reader].compact.each(&:close)
      out = +""
      err = +""
      readers = [out_reader && @limit.read(out_reader, out), @limit.read(err_reader, err),
                 (feed(in_writer, data) if data)].compact
      status = @limit.wait(pid, readers)
      return CommandResult.new(stdout: out, stderr: err, success: status.success?) if status

      CommandResult.new(stdout: out, stderr: "#{err}#{@limit.expired(argv.first)}\n", success: false)
    ensure
      [out_reader, out_writer, err_reader, err_writer, in_reader, in_writer].each { |io| io&.close unless io&.closed? }
    end

    # A thread that writes `data` to `writer` as bytes, with no line ending
    # changed, and closes it. A command that ends before it reads all of it
    # closes the pipe, which ends the thread.
    def feed(writer, data)
      Thread.new do
        writer.binmode.write(data)
      rescue IOError, SystemCallError
        nil
      ensure
        writer.close unless writer.closed?
      end
    end
  end
end
