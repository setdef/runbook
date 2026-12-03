# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/runbook/secret_source"

class SecretSourceTest < Minitest::Test
  def parse(mapping) = Runbook::SecretSource.parse(mapping, key: "api_key", file_example: "~/.config/forum/api-key")

  def test_takes_a_secret_reference
    source = parse("op_reference" => "op://VAULT/ITEM name/FIELD")

    assert_equal "op://VAULT/ITEM name/FIELD", source.op_reference
    assert_nil source.file
  end

  def test_takes_a_file_as_written
    source = parse("file" => "~/forum-key")

    assert_equal "~/forum-key", source.file
    assert_nil source.op_reference
  end

  def test_a_reference_without_the_op_scheme_is_invalid
    error = assert_raises(Runbook::SecretSource::Invalid) { parse("op_reference" => "VAULT/ITEM/FIELD") }

    assert_equal "op_reference must be a secret reference such as op://VAULT/ITEM/FIELD", error.message
  end

  def test_a_reference_that_is_not_text_is_invalid
    assert_raises(Runbook::SecretSource::Invalid) { parse("op_reference" => ["op://V/I/F"]) }
  end

  def test_a_file_that_is_not_a_path_is_invalid_and_the_message_gives_the_example
    ["", ["a"], 3].each do |file|
      error = assert_raises(Runbook::SecretSource::Invalid) { parse("file" => file) }

      assert_equal "file must be a path such as ~/.config/forum/api-key", error.message
    end
  end

  def test_both_sources_or_neither_is_invalid_and_the_message_says_why_an_environment_variable_is_not_one
    [{ "op_reference" => "op://V/I/F", "file" => "/k" }, {}, { "env" => "FORUM_API_KEY" }].each do |mapping|
      error = assert_raises(Runbook::SecretSource::Invalid) { parse(mapping) }

      assert_equal "under api_key, give op_reference or file, not both. An environment variable is not a source, " \
                   "since every child process inherits it.", error.message
    end
  end

  def test_something_other_than_a_mapping_is_invalid
    [nil, "op://V/I/F", ["a"]].each do |value|
      error = assert_raises(Runbook::SecretSource::Invalid) { parse(value) }

      assert_equal "api_key must have op_reference or file", error.message
    end
  end
end
