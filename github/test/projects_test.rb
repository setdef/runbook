# frozen_string_literal: true

require_relative "test_helper"

class ProjectsTest < Minitest::Test
  PROJECTS = File.expand_path("../../projects", __dir__)

  def test_every_project_file_loads
    files = Dir[File.join(PROJECTS, "*.yml")]

    assert_operator files.size, :>=, 4
    files.each { |file| RepoSetup::ProjectConfig.load(file) }
  end

  def test_proof_and_stryker_for_ruby_are_public_with_no_forum_category
    { "proof" => "setdef/Proof", "stryker_for_ruby" => "setdef/stryker_for_ruby" }.each do |file, repository|
      project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "#{file}.yml"))

      assert_equal repository, project.repository.to_s
      assert_equal "public", project.visibility
      assert_nil project.forum_slug
    end
  end

  def test_runbook_is_a_public_repository_with_a_description_and_no_forum_category
    project = RepoSetup::ProjectConfig.load(File.join(PROJECTS, "runbook.yml"))

    assert_equal "setdef/runbook", project.repository.to_s
    assert_equal "public", project.visibility
    refute_nil project.description
    assert_nil project.forum_slug
  end
end
