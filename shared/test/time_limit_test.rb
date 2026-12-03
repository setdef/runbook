# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "rbconfig"
require_relative "../lib/runbook/time_limit"

class TimeLimitTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  # Starts a Ruby program that runs `body`, with its standard output on a
  # pipe, and returns once the body has called `ready!`. Starting Ruby takes
  # about a second on a busy Windows machine, and a time limit must not pass
  # before the program has done what the test looks for.
  def start(body)
    ready = File.join(@dir, "ready")
    reader, writer = IO.pipe
    pid = Process.spawn(RbConfig.ruby, "-e", "def ready! = File.write(#{ready.inspect}, ''); #{body}", out: writer)
    writer.close
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 60
    until File.exist?(ready)
      flunk "the program never called ready!" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.01
    end
    [pid, reader]
  end

  # Whether the program that `start` made has ended: the pipe that is its
  # standard output reaches its end when the program does. (`Process.kill(0)`
  # says a killed process is there on Windows.)
  def ended?(reader)
    thread = Thread.new { reader.read }
    thread.join(5) ? true : !thread.kill
  end

  def seconds_since(started) = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

  def test_waits_a_second_for_a_reader_unless_told_otherwise
    assert_equal 1, Runbook::TimeLimit::DRAIN
  end

  def test_says_which_command_ran_past_how_many_seconds
    assert_equal "gh did not finish within 0.5 seconds, so the script stopped it", Runbook::TimeLimit.new(0.5).expired("gh")
  end

  def test_gives_the_status_of_a_process_that_ends_within_the_limit
    pid, reader = start("ready!; exit 3")

    status = Runbook::TimeLimit.new(10, drain: 1).wait(pid)

    assert_equal 3, status.exitstatus
  ensure
    reader.close
  end

  def test_kills_a_process_that_runs_past_the_limit_and_gives_no_status_but_keeps_what_it_wrote
    pid, reader = start("$stdout.sync = true; puts 'partial'; ready!; sleep 30")
    text = +""
    limit = Runbook::TimeLimit.new(0.5, drain: 1)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    status = limit.wait(pid, [limit.read(reader, text)])

    assert_nil status
    assert_equal "partial\n", text
    assert_operator seconds_since(started), :<, 10
    assert ended?(reader), "the process is still running"
  ensure
    reader.close
  end

  # A process that a process started may keep the pipe open after the
  # process ends, and the script still finishes.
  def test_stops_waiting_for_a_reader_that_a_process_left_behind_holds_open
    pid, reader = start("Process.spawn(#{RbConfig.ruby.inspect}, '-e', 'sleep 3'); ready!")
    limit = Runbook::TimeLimit.new(10, drain: 0.5)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    thread = limit.read(reader, +"")

    status = limit.wait(pid, [thread])

    assert status.success?
    assert_operator seconds_since(started), :<, 2.5
    assert thread.join(1), "the reader is still running"
  ensure
    reader.close
  end

  def test_ctrl_c_kills_the_process_and_reaches_the_caller
    pid, reader = start("ready!; sleep 30")
    presser = Thread.new { sleep 0.2 and Thread.main.raise(Interrupt) }

    assert_raises(Interrupt) { Runbook::TimeLimit.new(10, drain: 1).wait(pid) }

    assert ended?(reader), "the process is still running"
  ensure
    presser&.kill
    reader.close
  end

  def test_stops_reading_when_the_stream_is_closed
    reader, writer = IO.pipe
    limit = Runbook::TimeLimit.new(1, drain: 1)
    thread = limit.read(reader, +"")
    reader.close

    assert thread.join(5), "the reader is still running"
    assert_nil thread.value
  ensure
    writer.close
  end

  # After it has killed a process, the script waits for the process to be
  # gone. Here the kill does nothing, so the process ends by itself, a second
  # after it starts.
  def test_waits_for_a_process_to_be_gone_after_killing_it
    pid, reader = start("ready!; sleep 1")
    unkillable = Class.new(Runbook::TimeLimit) { private def signal(_pid) = nil }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    assert_nil unkillable.new(0.2, drain: 1).wait(pid)

    assert_operator seconds_since(started), :>, 0.6
  ensure
    reader.close
  end

  # A process may end by itself just as the limit passes, so that it is gone
  # when the script comes to kill it.
  def test_a_process_that_is_gone_when_the_script_comes_to_kill_it_is_no_error
    pid, reader = start("ready!; sleep 1")
    gone = Class.new(Runbook::TimeLimit) { private def signal(_pid) = raise(Errno::ESRCH) }

    assert_nil gone.new(0.2, drain: 1).wait(pid)
  ensure
    reader.close
  end
end
