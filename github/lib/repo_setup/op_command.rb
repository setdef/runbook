# frozen_string_literal: true

require "shellwords"

module RepoSetup
  # The 1Password CLI, `op`: runs it as an argument array, with no shell and
  # a time limit, and throws its standard output away so that no item's
  # secrets reach this process. `call` keeps what `op` says on standard
  # error, for the script to read; `interactive` lets `op` say it to the
  # person. `command` is the argument array that starts it, ["op"] unless the
  # person passes --op.
  class OpCommand
    # Whether `op` succeeded, and what it said on standard error.
    Result = Data.define(:success, :error) do
      def success? = success
    end

    # How long `op` may run, in seconds. Long enough for the person to
    # approve 1Password's prompt to unlock, short enough that no run waits
    # forever.
    TIMEOUT = 120

    # How long, in seconds, to wait for the rest of `op`'s standard error
    # once it has ended, in case a process it started still holds the pipe.
    DRAIN = 1

    # How long, in seconds, to wait for `op` to be gone once the script has
    # killed it, so that no run waits forever on a process the system won't end.
    REAP = 5

    # `stdin` is what `op` reads when the call sends no input: the person's
    # terminal, so that `op` can ask them to sign in or unlock 1Password.
    # `stderr` is where `interactive` lets `op` write: the person's terminal
    # too. `timeout` and `drain` are in seconds, as TIMEOUT and DRAIN are.
    def initialize(command = ["op"], stdin: $stdin, stderr: $stderr, timeout: TIMEOUT, drain: DRAIN)
      @command = command
      @stdin = stdin
      @stderr = stderr
      @timeout = timeout
      @drain = drain
    end

    # The command line for `args`, written as a person would type it.
    def words(*args) = Shellwords.join([*@command, *args])

    # Runs `op` with `args`. With `input`, sends it on `op`'s standard input
    # and closes that; without, gives `op` the caller's standard input.
    def call(*args, input: nil)
      err_reader, err_writer = IO.pipe
      in_reader, in_writer = IO.pipe if input
      pid = spawn(args, in: in_reader || @stdin, err: err_writer)
      [err_writer, in_reader].compact.each(&:close)
      finish(pid, err_reader, input && feed(in_writer, input))
    rescue SystemCallError => error
      not_started(error)
    ensure
      [err_reader, err_writer, in_reader, in_writer].each { |io| io.close if io && !io.closed? }
    end

    # Runs `op` with `args` and the caller's standard input, as `call` does,
    # but lets `op` write to the person's terminal on standard error, so that
    # a prompt to sign in or unlock 1Password, and any message, reaches them.
    # The Result's error is empty, unless `op` couldn't start or ran past its
    # time limit, which the script says itself.
    def interactive(*args)
      finish(spawn(args, in: @stdin, err: @stderr), nil, nil)
    rescue SystemCallError => error
      not_started(error)
    end

    private

    def spawn(args, **streams) = Process.spawn(*@command, *args, out: File::NULL, **streams)

    def not_started(error) = Result.new(success: false, error: "#{@command.first}: #{error.message}")

    def feed(writer, input)
      Thread.new do
        writer.binmode.write(input)
      rescue IOError, SystemCallError
        nil
      ensure
        writer.close unless writer.closed?
      end
    end

    def finish(pid, err_reader, feeder)
      error = +""
      reader = err_reader && Thread.new { collect(err_reader, error) }
      waiter = Thread.new { Process.wait2(pid).last }
      status = wait_for(pid, waiter)
      [reader, feeder].compact.each { |thread| thread.join(@drain) || thread.kill }
      return Result.new(success: status.success?, error: error) if status

      Result.new(success: false, error: "#{error}#{@command.first} did not finish within #{@timeout} seconds, so the script stopped it")
    end

    def collect(reader, text)
      reader.each_line { |line| text << line }
    rescue IOError
      nil
    end

    # The command's status, or nil once it has run past its time limit and the
    # script has stopped it. Ctrl-C stops it too, and goes on to the caller:
    # the command may not have heard it, and nothing is left to wait for it.
    def wait_for(pid, waiter)
      status = waiter.join(@timeout)&.value
      stop(pid, waiter) unless status
      status
    rescue Interrupt
      stop(pid, waiter)
      raise
    end

    def stop(pid, waiter)
      Process.kill(:KILL, pid)
      waiter.join(REAP)
    rescue SystemCallError
      nil
    end
  end
end
