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

  def test_the_proof_category_is_complete_and_its_texts_give_the_email_address
    file = File.expand_path("../../projects/proof.yml", __dir__)
    config = ForumSetup::ProjectConfig.load(file)

    assert_equal %w[Proof proof 177245 FFFFFF emoji white_check_mark],
                 [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
    assert_match(/\AThis is the community home of Proof\./, config.about)
    assert_includes config.about, "replies+proof@forum.setdef.com"
    assert_includes config.about, "https://github.com/setdef/Proof/blob/trunk/SECURITY.md"
    assert_includes config.about, "https://github.com/setdef/Proof"
    assert_includes config.template, "proof status"
  end

  def test_the_stryker_for_ruby_category_is_complete_and_its_texts_give_the_email_address
    file = File.expand_path("../../projects/stryker_for_ruby.yml", __dir__)
    config = ForumSetup::ProjectConfig.load(file)

    assert_equal ["Stryker (for Ruby)", "stryker-for-ruby", "F2C94C", "000000", "emoji", "dna"],
                 [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
    assert_match(/\AThis is the community home of Stryker \(for Ruby\)\./, config.about)
    assert_includes config.about, "replies+stryker-for-ruby@forum.setdef.com"
    assert_includes config.about, "https://github.com/setdef/stryker_for_ruby/blob/trunk/SECURITY.md"
    assert_includes config.about, "https://github.com/setdef/stryker_for_ruby"
    assert_includes config.template, "stryker --version"
  end

  def project(name) = ForumSetup::ProjectConfig.load(File.expand_path("../../projects/#{name}.yml", __dir__))

  def test_the_ratatui_ruby_rooibos_and_tokra_categories_have_the_values_the_forum_has
    { "ratatui_ruby" => %w[RatatuiRuby ratatui-ruby BF1E2E FFFFFF emoji rat],
      "rooibos" => %w[Rooibos rooibos 25AAE2 000000 emoji hot_beverage],
      "tokra" => %w[Tokra tokra F1592A FFFFFF emoji flying_saucer] }.each do |file, values|
      config = project(file)

      assert_equal values, [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
      assert_match(/\AThis is the community home of \[#{config.name}\]\(https:\/\/www\./, config.about)
      assert_includes config.about, "https://github.com/setdef/#{config.name}"
      assert_equal "", config.template
    end
  end

  def test_those_about_texts_are_the_forums_texts_down_to_the_last_link
    assert_includes project("ratatui_ruby").about, "- [Ruby Gem](https://rubygems.org/gems/ratatui_ruby)"
    assert_includes project("rooibos").about, "- [Ruby Gem](https://rubygems.org/gems/rooibos)"
    assert_includes project("tokra").about, "- [Ruby Gem](https://rubygems.org/gems/tokra)"
    refute_predicate project("tokra").about, :end_with?, "\n"
  end

  def test_the_ferro_category_is_complete_and_its_texts_give_the_email_address
    config = project("ferro")

    assert_equal %w[Ferro ferro B7410E FFFFFF emoji crab],
                 [config.name, config.slug, config.color, config.text_color, config.style, config.emoji]
    assert_match(/\AThis is the community home of Ferro\./, config.about)
    assert_operator config.about.lines.first.size, :<, 200
    assert_includes config.about, "replies+ferro@forum.setdef.com"
    assert_includes config.about, "https://github.com/setdef/Ferro"
    refute_includes config.about, "SECURITY.md"
    assert_includes config.template, "ruby --version"
  end

  def test_no_two_projects_share_a_category_color
    files = Dir[File.expand_path("../../projects/*.yml", __dir__)].select { |file| YAML.safe_load_file(file)["forum"] }
    colors = files.map { |file| ForumSetup::ProjectConfig.load(file).color }

    assert_equal colors.uniq, colors
  end
end
