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

  def test_stops_a_command_that_runs_past_its_time_limit
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = op("sleep 30", timeout: 0.5).call("vault", "get", "V")

    refute result.success?
    assert_includes result.error, "did not finish within 0.5 seconds"
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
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
end
