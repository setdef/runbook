# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class CommandRunnerTest < Minitest::Test
  def setup
    super
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
    super
  end

  def caller_input(text)
    File.join(@dir, "input").tap { |path| File.write(path, text) }
  end

  def run_ruby(code, input: "", timeout: RepoSetup::CommandRunner::TIMEOUT, **options)
    File.open(caller_input(input)) do |file|
      RepoSetup::CommandRunner.new(stdin: file, timeout: timeout).call([RbConfig.ruby, "-e", code], **options)
    end
  end

  def alive?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  end

  def test_the_command_reads_the_callers_standard_input
    result = run_ruby("print STDIN.read", input: "from the caller")

    assert_equal "from the caller", result.stdout
  end

  def test_a_command_does_not_get_a_pipe_for_standard_input
    result = run_ruby("print STDIN.stat.pipe?")

    assert_equal "false", result.stdout
  end

  def test_standard_output_and_standard_error_stay_apart
    result = run_ruby("print 'out'; warn 'err'")

    assert_equal ["out", "err\n", true], [result.stdout, result.stderr, result.success?]
  end

  def test_a_failing_command_reports_failure
    refute run_ruby("exit 3").success?
  end

  def test_a_lone_dash_argument_reaches_the_command_unchanged
    result = File.open(caller_input("")) do |file|
      RepoSetup::CommandRunner.new(stdin: file).call(["ruby", "-e", "print ARGV.inspect", "-"])
    end

    assert_equal '["-"]', result.stdout
  end

  def test_a_missing_command_is_a_failed_result
    result = RepoSetup::CommandRunner.new.call(["no-such-command-here"])

    refute result.success?
    assert_includes result.stderr, "no-such-command-here"
  end

  def test_stops_a_command_that_runs_past_its_time_limit_and_keeps_what_it_wrote_and_says_which_command_and_how_long
    pid_file = File.join(@dir, "pid")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    result = run_ruby("$stdout.sync = $stderr.sync = true; puts 'out'; warn 'err'; " \
                      "File.write(#{pid_file.inspect}, Process.pid.to_s); sleep 30", timeout: 1)

    refute result.success?
    assert_equal "out\n", result.stdout
    assert_equal "err\n#{RbConfig.ruby} did not finish within 1 seconds, so the script stopped it\n", result.stderr
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
    refute alive?(Integer(File.read(pid_file))), "the command is still running"
  end

  def test_a_command_that_ends_within_its_time_limit_is_not_stopped
    result = run_ruby("print 'done'", timeout: 30)

    assert_equal ["done", "", true], [result.stdout, result.stderr, result.success?]
  end

  def test_ctrl_c_stops_the_command_and_reaches_the_caller
    pid_file = File.join(@dir, "pid")
    presser = Thread.new do
      sleep 0.01 until File.exist?(pid_file) && Integer(File.read(pid_file), exception: false)
      Thread.main.raise(Interrupt)
    end

    assert_raises(Interrupt) { run_ruby("File.write(#{pid_file.inspect}, Process.pid.to_s); sleep 30") }

    refute alive?(Integer(File.read(pid_file))), "the command is still running"
  ensure
    presser&.kill
  end
end
