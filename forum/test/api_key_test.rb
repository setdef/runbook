# frozen_string_literal: true

require_relative "test_helper"

class ApiKeyTest < Minitest::Test
  def site(**changes)
    ForumSetup::SiteConfig.new(url: "https://f.example", api_user: "admin", key_command: nil, key_env: "KEY",
                               address_pattern: "r+%{slug}@f.example").with(**changes)
  end

  def test_reads_the_environment_variable_the_config_names
    assert_equal "abc", ForumSetup::ApiKey.new(site, env: { "KEY" => "abc\n" }).value
  end

  def test_runs_the_command_as_an_argument_array_and_strips_its_output
    seen = nil
    runner = ->(argv) { seen = argv; ["abc\n", true] }
    config = site(key_env: nil, key_command: ["op", "read", "#{OP}://V/I/f"])

    assert_equal "abc", ForumSetup::ApiKey.new(config, runner: runner).value
    assert_equal ["op", "read", "#{OP}://V/I/f"], seen
  end

  def test_a_failing_command_is_a_config_error_that_does_not_echo_its_output
    runner = ->(_argv) { ["leaked-secret", false] }
    config = site(key_env: nil, key_command: ["op", "read", "#{OP}://V/I/f"])

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(config, runner: runner).value }
    refute_includes error.message, "leaked-secret"
  end

  def test_an_empty_key_is_a_config_error
    assert_raises(ForumSetup::ConfigError) { ForumSetup::ApiKey.new(site, env: { "KEY" => " \n" }).value }
  end
end
