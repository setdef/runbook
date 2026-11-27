# frozen_string_literal: true

require_relative "test_helper"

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

  def run_ruby(code, input: "", **options)
    File.open(caller_input(input)) do |file|
      RepoSetup::CommandRunner.new(stdin: file).call(["ruby", "-e", code], **options)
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

  def test_stdin_data_reaches_the_command_as_the_file_named_by_a_lone_dash
    runner = RepoSetup::CommandRunner.new(stdin: File.open(caller_input("caller")))
    result = runner.call(["ruby", "-e", "print File.read(ARGV.first), STDIN.read", "-"], stdin: "payload")

    assert_equal "payloadcaller", result.stdout
  end

  def test_a_missing_command_is_a_failed_result
    result = RepoSetup::CommandRunner.new.call(["no-such-command-here"])

    refute result.success?
    assert_includes result.stderr, "no-such-command-here"
  end
end
