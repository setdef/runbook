# frozen_string_literal: true

require_relative "test_helper"

class RepoSetupSiteConfigTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "github.yml")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def load_config(yaml)
    File.write(@path, yaml)
    RepoSetup::SiteConfig.load(@path)
  end

  def test_loads_each_collaborator_with_its_role
    config = load_config("collaborators:\n  some-bot: maintain\n  other-bot: triage\n")

    assert_equal({ "some-bot" => "maintain", "other-bot" => "triage" }, config.collaborators)
  end

  def test_forum_url_is_optional_and_loses_its_trailing_slash
    assert_nil load_config("collaborators: {}\n").forum_url
    assert_equal "https://forum.example.com", load_config("forum_url: https://forum.example.com/\ncollaborators: {}\n").forum_url
  end

  def test_a_forum_url_that_is_not_text_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("forum_url: [1]\ncollaborators: {}\n") }
  end

  def test_an_empty_collaborators_mapping_is_allowed
    assert_empty load_config("collaborators: {}\n").collaborators
  end

  def test_a_role_outside_githubs_five_is_a_config_error_that_lists_them
    error = assert_raises(RepoSetup::ConfigError) { load_config("collaborators:\n  some-bot: owner\n") }

    assert_includes error.message, "some-bot"
    assert_includes error.message, "pull, triage, push, maintain, admin"
  end

  def test_a_missing_collaborators_mapping_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("other: 1\n") }
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: [a]\n") }
    assert_raises(RepoSetup::ConfigError) { load_config("- a\n") }
  end

  def test_a_missing_file_says_to_copy_the_example
    error = assert_raises(RepoSetup::ConfigError) { RepoSetup::SiteConfig.load(File.join(@dir, "none.yml")) }

    assert_includes error.message, "github.example.yml"
  end

  def test_bad_yaml_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: [") }
  end
end
