# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class ApiKeyTest < Minitest::Test
  OP_COMMAND = ["op", "read", "op://V/I/f"].freeze

  def setup
    super
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
    super
  end

  def site(**changes)
    ForumSetup::SiteConfig.new(url: "https://f.example", api_user: "admin", key_command: OP_COMMAND, key_file: nil,
                               address_pattern: "r+%{slug}@f.example").with(**changes)
  end

  def key_file(text)
    File.join(@dir, "key").tap { |file| File.write(file, text) }
  end

  # What File.stat says of a file with this mode. Ruby on Windows reports a
  # mode that doesn't change with chmod, so the tests say the mode themselves.
  def stat_with(mode) = ->(_file) { Struct.new(:mode).new(0o100000 | mode) }

  # An ApiKey on a system that applies a file's mode, whatever system the test runs on.
  def api_key(config, mode: 0o600, **ports) = ForumSetup::ApiKey.new(config, stat: stat_with(mode), windows: false, **ports)

  def test_runs_the_command_as_an_argument_array_and_strips_its_output
    seen = nil
    runner = ->(argv) { seen = argv; ["abc\n", true] }

    assert_equal "abc", ForumSetup::ApiKey.new(site, runner: runner).value
    assert_equal OP_COMMAND, seen
  end

  def test_the_default_runner_gives_the_command_the_callers_standard_input
    path = File.join(@dir, "in")
    File.write(path, "from the caller")
    File.open(path) do |file|
      out, ok = ForumSetup::ApiKey.default_runner(file).call(["ruby", "-e", "print STDIN.read"])

      assert_equal ["from the caller", true], [out, ok]
    end
  end

  def test_the_default_runner_reads_a_key_longer_than_a_pipe_holds
    out, ok = ForumSetup::ApiKey.default_runner(File::NULL).call([RbConfig.ruby, "-e", "print 'k' * 200_000"])

    assert_equal ["k" * 200_000, true], [out, ok]
  end

  def test_the_default_runner_says_a_command_that_cannot_start_failed
    out, ok = ForumSetup::ApiKey.default_runner(File::NULL).call([File.join(@dir, "no-such-op")])

    refute ok
    assert_includes out, "no-such-op"
  end

  def test_the_default_runner_stops_a_command_that_runs_past_its_time_limit_and_says_which_command_and_how_long
    runner = ForumSetup::ApiKey.default_runner(File::NULL, timeout: 0.1)

    error = assert_raises(ForumSetup::ConfigError) do
      runner.call([RbConfig.ruby, "-e", "print 'leaked-secret'; $stdout.flush; sleep 30"])
    end

    assert_equal "#{RbConfig.ruby} did not finish within 0.1 seconds, so the script stopped it", error.message
  end

  def test_the_default_runner_gives_a_person_two_minutes_to_approve_a_prompt
    assert_equal 120, ForumSetup::ApiKey::TIMEOUT
  end

  def test_a_failing_command_is_a_config_error_that_does_not_echo_its_output
    runner = ->(_argv) { ["leaked-secret", false] }

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(site, runner: runner).value }
    refute_includes error.message, "leaked-secret"
  end

  def test_an_empty_command_output_is_a_config_error
    runner = ->(_argv) { [" \n", true] }

    assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(site, runner: runner).value }
  end

  def test_reads_and_strips_the_file_the_config_names
    config = site(key_command: nil, key_file: key_file("abc\n"))

    assert_equal "abc", api_key(config).value
  end

  def test_a_file_that_group_can_read_is_refused_without_reading_it
    config = site(key_command: nil, key_file: key_file("leaked-secret"))

    error = assert_raises(ForumSetup::ConfigError) { api_key(config, mode: 0o640).value }
    assert_includes error.message, "has mode 0640, so other users can read the API key. Run: chmod 600"
    refute_includes error.message, "leaked-secret"
  end

  def test_a_file_that_others_can_read_is_refused
    config = site(key_command: nil, key_file: key_file("abc"))

    assert_raises(ForumSetup::ConfigError) { api_key(config, mode: 0o604).value }
  end

  def test_a_file_only_its_owner_can_read_is_accepted_when_read_only
    config = site(key_command: nil, key_file: key_file("abc"))

    assert_equal "abc", api_key(config, mode: 0o400).value
  end

  def test_the_mode_comes_from_the_file_system_unless_a_stat_is_given
    config = site(key_command: nil, key_file: key_file("abc"))
    File.chmod(0o600, config.key_file)

    assert_equal "abc", ForumSetup::ApiKey.new(config, windows: Gem.win_platform?, err: StringIO.new).value
  end

  def test_on_windows_a_file_is_accepted_whatever_its_mode_and_the_warning_says_where_to_keep_it
    config = site(key_command: nil, key_file: key_file("abc\n"))
    err = StringIO.new
    stat = ->(_file) { flunk "Ruby on Windows doesn't apply a file's mode, so it says nothing about who can read the file" }

    assert_equal "abc", ForumSetup::ApiKey.new(config, windows: true, err: err, stat: stat).value
    assert_equal "#{config.key_file} holds the API key, and this script can't check who may read it on Windows, since Ruby " \
                 "doesn't apply a file's mode there. Keep it in a folder under your user folder, which only you, the " \
                 "administrators, and the system can open by default.\n", err.string
  end

  def test_off_windows_a_file_only_its_owner_can_read_says_nothing
    config = site(key_command: nil, key_file: key_file("abc"))
    err = StringIO.new

    api_key(config, err: err).value

    assert_empty err.string
  end

  def test_on_windows_a_key_from_a_command_says_nothing
    err = StringIO.new

    ForumSetup::ApiKey.new(site, runner: ->(_argv) { ["abc", true] }, windows: true, err: err).value

    assert_empty err.string
  end

  def test_a_missing_file_is_a_config_error
    config = site(key_command: nil, key_file: File.join(@dir, "absent"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config, windows: true, err: StringIO.new).value }
    assert_includes error.message, "absent"
  end

  def test_an_empty_file_is_a_config_error
    config = site(key_command: nil, key_file: key_file(" \n"))

    assert_raises(ForumSetup::ConfigError) { api_key(config).value }
  end
end
