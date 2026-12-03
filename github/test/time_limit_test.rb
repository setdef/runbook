# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class TimeLimitTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  # Starts a Ruby program that runs `body`, with its standard output on a pipe.
  def start(body)
    reader, writer = IO.pipe
    pid = Process.spawn(RbConfig.ruby, "-e", body, out: writer)
    writer.close
    [pid, reader]
  end

  def alive?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  end

  def test_gives_the_status_of_a_process_that_ends_within_the_limit
    pid, reader = start("exit 3")

    status = RepoSetup::TimeLimit.new(10, drain: 1).wait(pid)

    assert_equal 3, status.exitstatus
  ensure
    reader.close
  end

  def test_kills_a_process_that_runs_past_the_limit_and_gives_no_status
    pid, reader = start("sleep 30")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    status = RepoSetup::TimeLimit.new(0.5, drain: 1).wait(pid)

    assert_nil status
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
    refute alive?(pid), "the process is still running"
  ensure
    reader.close
  end

  def test_keeps_what_the_process_wrote_before_it_was_killed
    pid, reader = start("$stdout.sync = true; puts 'partial'; sleep 30")
    text = +""
    limit = RepoSetup::TimeLimit.new(1, drain: 1)

    limit.wait(pid, [limit.read(reader, text)])

    assert_equal "partial\n", text
  ensure
    reader.close
  end

  def test_stops_waiting_for_a_reader_that_a_process_left_behind_holds_open
    pid, reader = start("Process.spawn(#{RbConfig.ruby.inspect}, '-e', 'sleep 3'); exit")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    limit = RepoSetup::TimeLimit.new(10, drain: 0.5)

    status = limit.wait(pid, [limit.read(reader, +"")])

    assert status.success?
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  ensure
    reader.close
  end

  def test_ctrl_c_kills_the_process_and_reaches_the_caller
    pid, reader = start("sleep 30")
    presser = Thread.new { sleep 0.2 and Thread.main.raise(Interrupt) }

    assert_raises(Interrupt) { RepoSetup::TimeLimit.new(10, drain: 1).wait(pid) }

    refute alive?(pid), "the process is still running"
  ensure
    presser&.kill
    reader.close
  end
end
