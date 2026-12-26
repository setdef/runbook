# frozen_string_literal: true

require_relative "test_helper"

class ProjectConfigTest < Minitest::Test
  include ConfigFiles

  def test_reads_the_forum_part_of_the_project_file
    project = ForumSetup::ProjectConfig.load(path("widget.yml"))

    assert_equal "Widget", project.name
    assert_equal "widget", project.slug
    assert_includes project.about, "About \"Widget\""
  end

  def test_other_parts_of_the_project_file_are_ignored
    write("widget.yml", "github:\n  repository: setdef/widget\n#{ConfigFiles::PROJECT}")

    assert_equal "widget", ForumSetup::ProjectConfig.load(path("widget.yml")).slug
  end

  def test_the_github_repository_is_read_when_the_file_names_one
    assert_nil ForumSetup::ProjectConfig.load(path("widget.yml")).github_repository

    write("widget.yml", "github:\n  repository: setdef/widget\n#{ConfigFiles::PROJECT}")

    assert_equal "setdef/widget", ForumSetup::ProjectConfig.load(path("widget.yml")).github_repository
  end

  def test_a_project_file_without_a_forum_part_is_a_config_error
    write("widget.yml", "github:\n  repository: setdef/widget\n")

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ProjectConfig.load(path("widget.yml")) }
    assert_includes error.message, "forum"
  end

  def test_a_missing_field_names_the_forum_part
    write("widget.yml", ConfigFiles::PROJECT.sub(/^  slug: widget\n/, ""))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ProjectConfig.load(path("widget.yml")) }
    assert_includes error.message, "forum.slug"
  end

  def test_a_color_that_is_not_six_hexadecimal_digits_is_a_config_error_naming_the_file_and_key
    ["#A2C93E", "A2C93", "A2C93E0", "GGGGGG", " A2C93E"].each do |color|
      write("widget.yml", ConfigFiles::PROJECT.sub("color: A2C93E", "color: #{color.inspect}"))

      error = assert_raises(ForumSetup::ConfigError, color) { ForumSetup::ProjectConfig.load(path("widget.yml")) }
      assert_includes error.message, path("widget.yml")
      assert_includes error.message, "forum.color"
      assert_includes error.message, color.inspect
    end
  end

  def test_a_text_color_that_is_not_six_hexadecimal_digits_is_a_config_error_naming_the_file_and_key
    write("widget.yml", ConfigFiles::PROJECT.sub('text_color: "000000"', 'text_color: "black"'))

    error = assert_raises(ForumSetup::ConfigError) { ForumSetup::ProjectConfig.load(path("widget.yml")) }
    assert_includes error.message, path("widget.yml")
    assert_includes error.message, "forum.text_color"
  end

  def test_a_color_of_either_letter_case_is_accepted
    write("widget.yml", ConfigFiles::PROJECT.sub("color: A2C93E", "color: a2c93e"))

    assert_equal "a2c93e", ForumSetup::ProjectConfig.load(path("widget.yml")).color
  end

  def test_a_color_that_yaml_reads_as_a_number_is_refused_with_the_advice_to_quote_it
    { "000000" => "0", "001122" => "594", "123456" => "123456" }.each do |written, read|
      write("widget.yml", ConfigFiles::PROJECT.sub('text_color: "000000"', "text_color: #{written}"))

      error = assert_raises(ForumSetup::ConfigError, written) { ForumSetup::ProjectConfig.load(path("widget.yml")) }
      assert_includes error.message, path("widget.yml")
      assert_includes error.message, "forum.text_color"
      assert_includes error.message, "Quote it"
      assert_includes error.message, "YAML read it as #{read}"
    end
  end

  # Projects may share a category, which its slug identifies.
  def test_no_two_categories_share_a_color
    files = Dir[File.expand_path("../../projects/*.yml", __dir__)].select { |file| YAML.safe_load_file(file)["forum"] }
    categories = files.map { |file| ForumSetup::ProjectConfig.load(file) }.uniq(&:slug)
    colors = categories.map(&:color)

    assert_equal colors.uniq, colors
  end
end
