# frozen_string_literal: true

require_relative "test_helper"

class ProjectsTest < Minitest::Test
  PROJECTS = File.expand_path("../../projects", __dir__)

  def test_every_project_file_loads
    files = Dir[File.join(PROJECTS, "*.yml")]

    assert_operator files.size, :>=, 4
    files.each { |file| RepoSetup::ProjectConfig.load(file) }
  end
end
