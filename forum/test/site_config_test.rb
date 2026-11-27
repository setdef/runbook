# frozen_string_literal: true

require_relative "test_helper"

class SiteConfigTest < Minitest::Test
  include ConfigFiles

  def test_an_op_reference_becomes_an_argument_array_for_op_read
    write("forum.yml", ConfigFiles::SITE.sub("env: FORUM_API_KEY", "op_reference: op://VAULT/ITEM name/FIELD"))

    site = ForumSetup::SiteConfig.load(path("forum.yml"))

    assert_equal ["op", "read", "op://VAULT/ITEM name/FIELD"], site.key_command
    assert_nil site.key_env
  end

  def test_an_op_reference_without_the_op_scheme_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub("env: FORUM_API_KEY", "op_reference: VAULT/ITEM/FIELD"))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
    assert_includes error.message, "op://VAULT/ITEM/FIELD"
  end

  def test_giving_both_key_sources_is_a_config_error
    write("forum.yml", ConfigFiles::SITE.sub("env: FORUM_API_KEY", "env: K\n  op_reference: op://V/I/f"))

    assert_raises(ForumSetup::ConfigError) { ForumSetup::SiteConfig.load(path("forum.yml")) }
  end

  def test_the_url_loses_its_trailing_slash
    assert_equal "https://forum.example.com", ForumSetup::SiteConfig.load(path("forum.yml")).url
  end
end
