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

  def test_the_discourse_git_patches_category_is_complete_and_its_texts_give_the_email_address
    file = File.expand_path("../../projects/discourse-git-patches.yml", __dir__)
    config = ForumSetup::ProjectConfig.load(file)

    assert_equal %w[discourse-git-patches discourse-git-patches 3D7BFD FFFFFF emoji page_facing_up],
                 [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
    assert_match(/\AThis is the community home of discourse-git-patches\./, config.about)
    assert_includes config.about, "replies+discourse-git-patches@forum.setdef.com"
    assert_includes config.about, "https://github.com/setdef/discourse-git-patches"
    assert_includes config.template, "/admin"
  end

  def test_the_cutter_category_is_complete_and_its_texts_give_the_email_address
    file = File.expand_path("../../projects/cutter.yml", __dir__)
    config = ForumSetup::ProjectConfig.load(file)

    assert_equal %w[Cutter cutter 7A3E9D FFFFFF emoji scissors],
                 [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
    assert_match(/\AThis is the community home of Cutter\./, config.about)
    assert_includes config.about, "replies+cutter@forum.setdef.com"
    assert_includes config.about, "https://github.com/setdef/Cutter"
    assert_includes config.template, "workflow"
  end
end
