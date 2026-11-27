# frozen_string_literal: true

require_relative "test_helper"

class SiteConfigTest < Minitest::Test
  include ConfigFiles

  def test_an_op_reference_becomes_an_argument_array_for_op_read
    write("forum.yml", ConfigFiles::SITE.sub("op://VAULT/ITEM/FIELD", "op://VAULT/ITEM name/FIELD"))

    site = ForumSetup::SiteConfig.load(path("forum.yml"))

    assert_equal ["op", "read", "op://VAULT/ITEM name/FIELD"], site.key_command
    assert_nil site.key_file
  end

  def test_a_file_becomes_an_absolute_path
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "file: ~/forum-key"))

    site = ForumSetup::SiteConfig.load(path("forum.yml"))

    assert_equal File.join(Dir.home, "forum-key"), site.key_file
    assert_nil site.key_command
  end

  def test_a_file_that_is_not_a_string_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "file: [a]"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
    assert_includes error.message, "file must be a path"
  end

  def test_an_env_key_is_a_config_error_that_says_where_to_put_the_secret
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "env: FORUM_API_KEY"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
    assert_includes error.message, "op_reference or file"
    assert_includes error.message, "under api_key, give op_reference or file, not both. An environment variable is not a source"
  end

  def test_giving_no_key_source_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub(/  op_reference: .*
/, ""))

    assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
  end

  def test_an_op_reference_without_the_op_scheme_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub("op://VAULT/ITEM/FIELD", "VAULT/ITEM/FIELD"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
    assert_includes error.message, "op://VAULT/ITEM/FIELD"
  end

  def test_giving_both_key_sources_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub("op_reference:", "file: /k\n  op_reference:"))

    assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
  end

  def test_the_url_loses_its_trailing_slash
    assert_equal "https://forum.example.com", ForumSetup::SiteConfig.load(path("forum.yml")).url
  end
end
