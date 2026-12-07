# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class CommandRunnerTest < Minitest::Test
  include Heartbeat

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

  def caller_output = File.join(@dir, "output")

  # Runs Ruby with `code`, with `input` as the caller's standard input, or
  # with what `input_source` reads in its place. The caller has written
  # `said` to its standard output before the call, and what that received is
  # in `caller_output` afterward.
  def run_ruby(code, input: "", timeout: RepoSetup::CommandRunner::TIMEOUT, input_source: nil, said: "", **options)
    File.open(caller_input(input)) do |stdin|
      File.open(caller_output, "w") do |stdout|
        stdout.write(said)
        RepoSetup::CommandRunner.new(stdin: stdin, stdout: stdout, timeout: timeout)
                                .call([RbConfig.ruby, "-e", code], input: input_source, **options)
      end
    end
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

  # A time limit that has passed before Ruby has started: starting Ruby takes
  # about a second on a busy Windows machine, so the tests that don't look at
  # what the command did use a limit that is over at once.
  def test_stops_a_command_that_runs_past_its_time_limit_and_says_which_command_and_how_long
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    result = run_ruby("sleep 30", timeout: 0.1)

    refute result.success?
    assert_equal "#{RbConfig.ruby} did not finish within 0.1 seconds, so the script stopped it\n", result.stderr
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
  end

  def test_stops_the_command_that_ran_past_its_time_limit
    beat = File.join(@dir, "beat")

    result = run_ruby(beating(beat), timeout: 0.1)

    refute result.success?
    assert stopped_beating?(beat), "the command is still running"
  end

  # A call that hangs holds the script for this long, and a paginated `gh api`
  # over thousands of tags takes tens of requests of 100 items each.
  def test_gives_a_command_three_minutes
    assert_equal 180, RepoSetup::CommandRunner::TIMEOUT
  end

  def test_a_command_that_ends_within_its_time_limit_is_not_stopped
    result = run_ruby("print 'done'", timeout: 30)

    assert_equal ["done", "", true], [result.stdout, result.stderr, result.success?]
  end

  def test_ctrl_c_stops_the_command_and_reaches_the_caller
    beat = File.join(@dir, "beat")
    presser = Thread.new do
      sleep 0.01 until File.size?(beat)
      Thread.main.raise(Interrupt)
    end

    assert_raises(Interrupt) { run_ruby(beating(beat)) }

    assert stopped_beating?(beat), "the command is still running"
  ensure
    presser&.kill
  end

  def test_input_reaches_the_command_on_standard_input_byte_for_byte_in_place_of_the_callers
    key = "-----BEGIN KEY-----\nabc\n-----END KEY-----\n"

    run_ruby("STDIN.binmode; print STDIN.read.unpack1('H*')", input: "from the caller", write: true,
                                                              input_source: StringIO.new(key))

    assert_equal key.unpack1("H*"), File.read(caller_output)
  end

  def test_a_command_given_input_writes_to_the_callers_standard_output
    result = run_ruby("print 'to the person'; warn 'err'", input_source: StringIO.new("in"))

    assert_equal ["to the person", "", "err\n", true],
                 [File.read(caller_output), result.stdout, result.stderr, result.success?]
  end

  def test_what_the_caller_wrote_before_the_command_runs_comes_before_what_the_command_writes
    run_ruby("print 'from the command'", said: "from the caller, ", input_source: StringIO.new("in"))

    assert_equal "from the caller, from the command", File.read(caller_output)
  end

  def test_a_command_given_input_does_not_get_a_pipe_for_standard_output
    run_ruby("print STDOUT.stat.pipe?", input_source: StringIO.new("in"))

    assert_equal "false", File.read(caller_output)
  end

  def test_a_command_without_input_has_its_standard_output_captured
    result = run_ruby("print 'captured'")

    assert_equal ["captured", ""], [result.stdout, File.read(caller_output)]
  end

  def test_input_is_read_only_when_the_command_runs
    source = Object.new
    def source.read = raise(RepoSetup::CommandFailed, "could not read the input")

    error = assert_raises(RepoSetup::CommandFailed) { run_ruby("print 1", input_source: source) }

    assert_equal "could not read the input", error.message
  end

  def test_a_command_that_reads_none_of_its_input_still_finishes
    result = run_ruby("print 'done'", input_source: StringIO.new("x" * 1_000_000))

    assert_equal ["done", true], [File.read(caller_output), result.success?]
  end
end
