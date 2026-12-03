# frozen_string_literal: true

module Runbook
  # A time limit on a child process, so that no script waits forever on one
  # that hangs. `wait` waits for the process and kills it when the limit
  # passes; `read` collects what it writes, so that what it wrote before it
  # was killed is kept. `expired` words the message that says the script
  # stopped it.
  class TimeLimit
    # How long, in seconds, to wait for a process to be gone once the script
    # has killed it, so that no run waits forever on a process the system
    # won't end.
    REAP = 5

    # How long, in seconds, to wait for each reader of a process's output
    # once it has ended, in case a process it started still holds the pipe.
    DRAIN = 1

    # `seconds` is how long the process may run. `drain` is how long, in
    # seconds, to wait for each reader of its output once it has ended, as
    # DRAIN is.
    def initialize(seconds, drain: DRAIN)
      @seconds = seconds
      @drain = drain
    end

    # The message that says `command` ran past the limit and the script
    # stopped it, with no end of line.
    def expired(command) = "#{command} did not finish within #{@seconds} seconds, so the script stopped it"

    # Waits for the process `pid` and returns its Process::Status, or nil once
    # it has run past the limit and the script has killed it: Windows reports
    # a killed process as having succeeded, so its status can't be returned.
    # Then waits for each of the `readers`, the threads that `read` made, for
    # at most the drain time, and stops any that is still running. Ctrl-C
    # kills the process too, then reaches the caller: the process may not
    # have heard it, and nothing is left to wait for it.
    def wait(pid, readers = [])
      waiter = Thread.new { Process.wait2(pid).last }
      status = wait_for(pid, waiter)
      readers.each { |reader| reader.join(@drain) || reader.kill }
      status
    end

    # A thread that appends what `io` gives, line by line, to `text`, until
    # `io` ends or is closed.
    def read(io, text)
      Thread.new do
        io.each_line { |line| text << line }
      rescue IOError
        nil
      end
    end

    private

    def wait_for(pid, waiter)
      status = waiter.join(@seconds)&.value
      kill(pid, waiter) unless status
      status
    rescue Interrupt
      kill(pid, waiter)
      raise
    end

    def kill(pid, waiter)
      signal(pid)
      waiter.join(REAP)
    rescue SystemCallError
      nil
    end

    def signal(pid) = Process.kill(:KILL, pid)
  end
end
