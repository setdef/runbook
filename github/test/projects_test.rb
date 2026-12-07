# frozen_string_literal: true

require_relative "test_helper"

class ProjectsTest < Minitest::Test
  PROJECTS = File.expand_path("../../projects", __dir__)

  def test_every_project_file_loads
    files = Dir[File.join(PROJECTS, "*.yml")]

    assert_operator files.size, :>=, 4
    files.each { |file| RepoSetup::ProjectConfig.load(file) }
  end

  def test_proof_and_stryker_for_ruby_are_public_with_a_forum_category
    { "proof" => ["setdef/Proof", "proof"],
      "stryker_for_ruby" => ["setdef/stryker_for_ruby", "stryker-for-ruby"] }.each do |file, (repository, slug)|
      project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "#{file}.yml"))

      assert_equal repository, project.repository.to_s
      assert_equal "public", project.visibility
      assert_equal slug, project.forum_slug
    end
  end

  def test_runbook_is_a_public_repository_with_a_description_and_no_forum_category
    project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "runbook.yml"))

    assert_equal "setdef/runbook", project.repository.to_s
    assert_equal "public", project.visibility
    refute_nil project.description
    assert_nil project.forum_slug
  end

  def test_cutter_is_a_public_repository_with_a_description_and_a_forum_category
    project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "cutter.yml"))

    assert_equal "setdef/Cutter", project.repository.to_s
    assert_equal "public", project.visibility
    refute_nil project.description
    assert_equal "cutter", project.forum_slug
  end

  def test_discourse_git_patches_is_public_with_a_description_and_a_forum_category
    project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "discourse-git-patches.yml"))

    assert_equal "setdef/discourse-git-patches", project.repository.to_s
    assert_equal "public", project.visibility
    assert_equal "A Discourse plugin that shows patches sent with git send-email as readable diffs, with a download for git am",
                 project.description
    assert_equal "discourse-git-patches", project.forum_slug
  end

  def test_ratatui_ruby_rooibos_tokra_and_ferro_are_public_with_the_description_github_has_and_a_forum_category
    { "ratatui_ruby" => ["setdef/RatatuiRuby", "ratatui-ruby", "💎 Unofficial Ruby wrapper for Ratatui 👨‍🍳🐀."],
      "rooibos" => ["setdef/Rooibos", "rooibos", "☕ The Elm Architecture for RatatuiRuby 💎 👨‍🍳🐀."],
      "tokra" => ["setdef/Tokra", "tokra", "Tokra is a port of [Tauri](https://tauri.app) to Ruby. " \
                                           "Tokra is currently in a pre-alpha, technical preview stage."],
      "ferro" => ["setdef/Ferro", "ferro", "Ferro binds popular Rust crates to Ruby gems, one to one. " \
                                           "Ferro is currently in a pre-alpha, technical preview stage."] }.each do |file, (repository, slug, description)|
      project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "#{file}.yml"))

      assert_equal repository, project.repository.to_s
      assert_equal "public", project.visibility
      assert_equal description, project.description
      assert_equal slug, project.forum_slug
    end
  end

  # Fledge's release job acts as Cutter's GitHub App, with the key in its
  # environment release.
  def test_fledge_asks_for_the_settings_of_cutters_github_app_and_no_other_project_does
    asking = Dir[File.join(PROJECTS, "*.yml")].select { |file| RepoSetup::ProjectConfig.load(file).cutter_app }

    assert_equal ["fledge.yml"], asking.map { |file| File.basename(file) }
  end
end
