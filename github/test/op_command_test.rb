# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

# Runs a Ruby script in place of `op`, so that the real process code runs.
class OpCommandTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  # A stand-in for `op` that runs `body`, a Ruby program.
  def op(body, **options)
    script = File.join(@dir, "op.rb")
    File.write(script, body)
    RepoSetup::OpCommand.new([RbConfig.ruby, script], **options)
  end

  # The stand-in writes its input as hexadecimal, since Windows turns CRLF
  # into LF in text that the script reads from `op`'s standard error.
  def test_passes_the_arguments_as_an_array_and_input_on_standard_input_byte_for_byte
    input = "{\"value\":\"-----BEGIN\\n\"}\r\nline two\n"
    result = op(%($stdin.binmode; $stderr.write(ARGV.inspect + "|" + $stdin.read.unpack1("H*"))))
             .call("item", "create", "a b;c", "-", input: input)

    assert result.success?
    assert_equal %(["item", "create", "a b;c", "-"]|#{input.unpack1('H*')}), result.error
  end

  # `op item get` prints the item, so its standard output goes neither to the
  # script nor to the person's terminal.
  def test_throws_standard_output_away
    shown = File.join(@dir, "terminal")
    result = with_standard_output(shown) { op(%(print "the item, with its secrets"; exit 3)).call("item", "get", "x") }

    refute result.success?
    refute_includes result.error, "secrets"
    assert_empty File.read(shown)
  end

  def with_standard_output(path)
    saved = $stdout.dup
    $stdout.reopen(path, "w")
    yield
  ensure
    $stdout.reopen(saved)
    saved.close
  end

  def test_gives_the_command_the_callers_standard_input_when_there_is_no_input
    path = File.join(@dir, "terminal")
    File.write(path, "typed")
    result = File.open(path) { |terminal| op(%($stderr.print $stdin.read), stdin: terminal).call("vault", "get", "V") }

    assert_equal "typed", result.error
  end

  # A time limit that leaves the stand-in time to start and write its process
  # ID, as long as a start takes here: a fixed half second is too short for
  # Ruby on a Windows machine that is busy, where the limit would stop the
  # stand-in before it wrote anything.
  def time_limit_after_a_start(pid_file)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    op(%(File.write(#{pid_file.inspect}, Process.pid.to_s))).call("vault", "get", "V")
    0.5 + (3 * (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started))
  end

  def test_stops_a_command_that_runs_past_its_time_limit
    pid_file = File.join(@dir, "pid")
    limit = time_limit_after_a_start(pid_file)
    File.delete(pid_file)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = op(%(File.write(#{pid_file.inspect}, Process.pid.to_s); sleep 30), timeout: limit).call("vault", "get", "V")

    refute result.success?
    assert_includes result.error, "did not finish within #{limit} seconds"
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, limit + 10
    assert_raises(Errno::ESRCH, "op is still running") { Process.kill(0, Integer(File.read(pid_file))) }
  end

  # A process that `op` starts may keep its standard error open after `op`
  # ends, and the script still finishes within its time limit.
  def test_finishes_when_a_process_op_started_keeps_its_standard_error_open
    pid_file = File.join(@dir, "pid")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = op(%(File.write(#{pid_file.inspect}, Process.spawn(#{RbConfig.ruby.inspect}, "-e", "sleep 30").to_s); warn "done"),
                drain: 0.5).call("vault", "get", "V")

    assert result.success?
    assert_includes result.error, "done"
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
  ensure
    stop_left_running(pid_file)
  end

  def stop_left_running(pid_file)
    Process.kill(:KILL, Integer(File.read(pid_file))) if File.exist?(pid_file)
  rescue Errno::ESRCH
    nil
  end

  # A prompt to sign in or unlock has to reach the person, so `interactive`
  # gives `op` the person's standard error, and keeps none of it.
  def test_interactive_lets_op_write_to_the_persons_standard_error_and_throws_standard_output_away
    terminal = File.join(@dir, "terminal")
    result = File.open(terminal, "w") do |stderr|
      op(%(print "the vault's details"; warn "Enter the password"; exit 1), stderr: stderr).interactive("vault", "get", "V")
    end

    refute result.success?
    assert_equal "", result.error
    assert_equal "Enter the password\n", File.read(terminal)
  end

  def test_interactive_gives_the_command_the_callers_standard_input
    path = File.join(@dir, "typed")
    File.write(path, "typed")
    result = File.open(path) { |terminal| op(%(exit($stdin.read == "typed" ? 0 : 1)), stdin: terminal).interactive("vault", "get", "V") }

    assert result.success?
  end

  def test_interactive_stops_a_command_that_runs_past_its_time_limit
    result = op(%(sleep 30), timeout: 0.5, stderr: File::NULL).interactive("vault", "get", "V")

    refute result.success?
    assert_includes result.error, "did not finish within 0.5 seconds"
  end

  def test_interactive_says_why_a_command_cannot_start
    result = RepoSetup::OpCommand.new([File.join(@dir, "no-such-op")]).interactive("vault", "get", "V")

    refute result.success?
    assert_includes result.error, "no-such-op"
  end

  def test_a_command_that_cannot_start_fails_and_says_why
    result = RepoSetup::OpCommand.new([File.join(@dir, "no-such-op")]).call("vault", "get", "V")

    refute result.success?
    assert_includes result.error, "no-such-op"
  end

  def test_says_the_command_as_a_person_would_type_it
    assert_equal "op item get Cutter\\ for\\ setdef --vault Private",
                 RepoSetup::OpCommand.new(["op"]).words("item", "get", "Cutter for setdef", "--vault", "Private")
  end

  # Presses Ctrl-C, as the person does at the keyboard, once the stand-in
  # has written its process ID to `pid_file`.
  def press_ctrl_c_once_running(pid_file)
    Thread.new do
      sleep 0.01 until File.exist?(pid_file) && Integer(File.read(pid_file), exception: false)
      Thread.main.raise(Interrupt)
    end
  end

  def test_ctrl_c_stops_the_command_and_ends_the_call_with_it
    pid_file = File.join(@dir, "pid")
    presser = press_ctrl_c_once_running(pid_file)

    assert_raises(Interrupt) { op(%(File.write(#{pid_file.inspect}, Process.pid.to_s); sleep 30)).call("vault", "get", "V") }

    assert_raises(Errno::ESRCH, "op is still running") { Process.kill(0, Integer(File.read(pid_file))) }
  ensure
    presser&.kill
    stop_left_running(pid_file)
  end

  def test_interactive_ctrl_c_stops_the_command_and_ends_the_call_with_it
    pid_file = File.join(@dir, "pid")
    presser = press_ctrl_c_once_running(pid_file)

    assert_raises(Interrupt) do
      op(%(File.write(#{pid_file.inspect}, Process.pid.to_s); sleep 30), stderr: File::NULL).interactive("vault", "get", "V")
    end

    assert_raises(Errno::ESRCH, "op is still running") { Process.kill(0, Integer(File.read(pid_file))) }
  ensure
    presser&.kill
    stop_left_running(pid_file)
  end
end
