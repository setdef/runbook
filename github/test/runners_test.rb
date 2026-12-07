# frozen_string_literal: true

require_relative "test_helper"

# The runners that wrap the port to the system: a dry run's, and the one
# that says what a write is about to run.
class RunnersTest < Minitest::Test
  def setup
    @machine = FakeMachine.new.with_repository("setdef/widget")
    @out = StringIO.new
  end

  # An input whose reading fails the test, for a command that must not read it.
  def unreadable
    Object.new.tap { |input| def input.read = raise("the input was read") }
  end

  def test_a_dry_run_neither_runs_a_write_nor_reads_its_input
    runner = RepoSetup::DryRunRunner.new(@machine, @out)

    assert runner.call(%w[gh secret set KEY], write: true, input: unreadable).success?

    assert_equal "Would run: gh secret set KEY\n", @out.string
    assert_empty @machine.commands
  end

  def test_a_dry_run_runs_a_read_with_its_input
    RepoSetup::DryRunRunner.new(@machine, @out).call(%w[gh api repos/setdef/widget], input: StringIO.new("in"))

    assert_equal [[%w[gh api repos/setdef/widget], "in"]], @machine.inputs
  end

  def test_the_logging_runner_says_what_a_write_runs_and_passes_its_input_on
    RepoSetup::LoggingRunner.new(@machine, @out).call(%w[gh secret set KEY], write: true, input: StringIO.new("key"))

    assert_equal "About to run: gh secret set KEY\n", @out.string
    assert_equal [[%w[gh secret set KEY], "key"]], @machine.inputs
  end
end
