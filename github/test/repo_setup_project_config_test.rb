# frozen_string_literal: true

require_relative "test_helper"

class RepoSetupProjectConfigTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "widget.yml")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def load_project(yaml)
    File.write(@path, yaml)
    RepoSetup::ProjectConfig.load(@path)
  end

  def test_reads_the_repository_visibility_and_description_from_the_github_part
    project = load_project("github:\n  repository: setdef/widget\n  visibility: private\n  description: A widget\n")

    assert_equal "setdef/widget", project.repository.to_s
    assert_equal "private", project.visibility
    assert_equal "A widget", project.description
    assert_nil project.forum_slug
  end

  def test_the_file_is_the_absolute_path_of_the_project_file_even_when_loaded_by_a_relative_path
    File.write(@path, "github:\n  repository: setdef/widget\n  visibility: public\n")

    project = Dir.chdir(@dir) { RepoSetup::ProjectConfig.load("widget.yml") }

    assert_equal File.realpath(@path), File.realpath(project.file)
    assert_equal project.file, File.expand_path(project.file)
  end

  def test_the_forum_part_gives_the_category_slug_and_other_forum_keys_are_ignored
    project = load_project("github:\n  repository: setdef/widget\n  visibility: public\nforum:\n  slug: widget\n  color: A2C93E\n")

    assert_equal "widget", project.forum_slug
  end

  def test_the_description_is_optional
    assert_nil load_project("github:\n  repository: setdef/widget\n  visibility: public\n").description
  end

  def test_a_file_with_no_github_part_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_project("forum:\n  slug: widget\n") }
    assert_raises(RepoSetup::ConfigError) { load_project("- a\n") }
  end

  def test_a_missing_or_bad_repository_or_visibility_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_project("github:\n  visibility: public\n") }
    assert_raises(RepoSetup::ConfigError) { load_project("github:\n  repository: widget\n  visibility: public\n") }
    assert_raises(RepoSetup::ConfigError) { load_project("github:\n  repository: setdef/widget\n") }
    error = assert_raises(RepoSetup::ConfigError) { load_project("github:\n  repository: setdef/widget\n  visibility: secret\n") }
    assert_includes error.message, "public or private"
  end

  def test_a_forum_part_without_a_slug_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_project("github:\n  repository: setdef/widget\n  visibility: public\nforum:\n  name: W\n") }
  end

  def test_a_missing_file_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { RepoSetup::ProjectConfig.load(File.join(@dir, "none.yml")) }
  end

  def test_cutter_app_is_false_unless_the_github_part_says_true
    assert_equal false, load_project("github:\n  repository: setdef/widget\n  visibility: public\n").cutter_app
    assert_equal true, load_project("github:\n  repository: setdef/widget\n  visibility: public\n  cutter_app: true\n").cutter_app
  end

  def test_a_cutter_app_that_is_not_true_or_false_is_a_config_error
    ["yes please", "1", "\"true\""].each do |value|
      error = assert_raises(RepoSetup::ConfigError, value) do
        load_project("github:\n  repository: setdef/widget\n  visibility: public\n  cutter_app: #{value}\n")
      end

      assert_equal "#{@path}: github.cutter_app must be true or false", error.message
    end
  end

  def test_rubygems_is_false_unless_the_github_part_says_true
    base = "github:\n  repository: setdef/widget\n  visibility: public\n"

    assert_equal false, load_project(base).rubygems
    assert_equal false, load_project("#{base}  rubygems: false\n").rubygems
    assert_equal true, load_project("#{base}  rubygems: true\n").rubygems
    assert_equal false, load_project("#{base}  rubygems: true\n").cutter_app
  end

  def test_a_rubygems_that_is_not_true_or_false_is_a_config_error
    ["yes please", "1", "\"true\"", ""].each do |value|
      error = assert_raises(RepoSetup::ConfigError, value) do
        load_project("github:\n  repository: setdef/widget\n  visibility: public\n  rubygems: #{value}\n")
      end

      assert_equal "#{@path}: github.rubygems must be true or false", error.message
    end
  end

  def test_homebrew_and_scoop_are_false_unless_the_github_part_says_true
    base = "github:\n  repository: setdef/widget\n  visibility: public\n"

    assert_equal [false, false], load_project(base).to_h.values_at(:homebrew, :scoop)
    assert_equal [true, false], load_project("#{base}  homebrew: true\n").to_h.values_at(:homebrew, :scoop)
    assert_equal [false, true], load_project("#{base}  homebrew: false\n  scoop: true\n").to_h.values_at(:homebrew, :scoop)
  end

  def test_a_homebrew_or_scoop_that_is_not_true_or_false_is_a_config_error
    %w[homebrew scoop].product(["yes please", "1", "\"true\"", ""]).each do |key, value|
      error = assert_raises(RepoSetup::ConfigError, "#{key}: #{value}") do
        load_project("github:\n  repository: setdef/widget\n  visibility: public\n  #{key}: #{value}\n")
      end

      assert_equal "#{@path}: github.#{key} must be true or false", error.message
    end
  end

  def test_pages_is_nil_unless_the_github_part_says_actions
    assert_nil load_project("github:\n  repository: setdef/widget\n  visibility: public\n").pages
    assert_equal "actions", load_project("github:\n  repository: setdef/widget\n  visibility: public\n  pages: actions\n").pages
  end

  def test_a_pages_that_is_not_actions_is_a_config_error
    ["branch", "true", "[actions]", "Actions"].each do |value|
      error = assert_raises(RepoSetup::ConfigError, value) do
        load_project("github:\n  repository: setdef/widget\n  visibility: public\n  pages: #{value}\n")
      end

      assert_equal "#{@path}: github.pages must be actions", error.message
    end
  end
end
