# frozen_string_literal: true

require_relative "test_helper"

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

  def key_file(text, mode: 0o600)
    File.join(@dir, "key").tap do |file|
      File.write(file, text)
      File.chmod(mode, file)
    end
  end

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

    assert_equal "abc", ForumSetup::ApiKey.new(config).value
  end

  def test_a_file_that_group_can_read_is_refused_without_reading_it
    config = site(key_command: nil, key_file: key_file("leaked-secret", mode: 0o640))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config).value }
    assert_includes error.message, "has mode 0640, so other users can read the API key. Run: chmod 600"
    refute_includes error.message, "leaked-secret"
  end

  def test_a_file_that_others_can_read_is_refused
    config = site(key_command: nil, key_file: key_file("abc", mode: 0o604))

    assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config).value }
  end

  def test_a_file_only_its_owner_can_read_is_accepted_when_read_only
    config = site(key_command: nil, key_file: key_file("abc", mode: 0o400))

    assert_equal "abc", ForumSetup::ApiKey.new(config).value
  end

  def test_a_missing_file_is_a_config_error
    config = site(key_command: nil, key_file: File.join(@dir, "absent"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config).value }
    assert_includes error.message, "absent"
  end

  def test_an_empty_file_is_a_config_error
    config = site(key_command: nil, key_file: key_file(" \n"))

    assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config).value }
  end
end
