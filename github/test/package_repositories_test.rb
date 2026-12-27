# frozen_string_literal: true

require_relative "publisher_runs"

# What new_repo_setup.rb says about the tap and the bucket of a project whose
# releases go to them.
class PackageRepositoriesTest < Minitest::Test
  include PublisherRuns

  def missing(kind, channel)
    "To do: The #{kind} setdef/#{channel == 'homebrew' ? 'homebrew-tap' : 'scoop-bucket'} doesn't exist. It has to " \
      "exist before cutter connect #{channel} runs, which would otherwise make one without the shared settings."
  end

  def test_says_that_a_missing_tap_and_bucket_have_to_exist_before_cutter_connect
    write_project("homebrew: true", "scoop: true")
    settled_repository

    assert_equal 0, run_setup

    assert_includes @out.string, missing("tap", "homebrew")
    assert_includes @out.string, missing("bucket", "scoop")
  end

  def test_says_that_a_tap_that_exists_is_there
    settled_repository
    @machine.with_repository("setdef/homebrew-tap")

    assert_equal 0, run_setup

    assert_includes @out.string, "Already: the tap setdef/homebrew-tap exists\n"
    refute_includes @out.string, "doesn't exist"
    refute_includes @out.string, "bucket"
  end

  def test_a_dry_run_says_it_too_for_a_repository_that_does_not_exist
    assert_equal 0, run_setup("--dry-run")

    assert_includes @out.string, missing("tap", "homebrew")
    assert_empty @machine.repositories
  end

  def test_the_audit_does_not_call_a_missing_tap_drift
    settled_repository

    assert_equal 0, run_audit, @out.string

    refute_includes @out.string, "homebrew-tap"
  end

  def test_the_script_says_nothing_about_them_for_a_project_that_publishes_to_neither
    write_project
    settled_repository

    assert_equal 0, run_setup

    refute_includes @out.string, "homebrew-tap"
    refute(@machine.commands.any? { |argv| argv.include?("repos/setdef/homebrew-tap") })
  end

  def test_setdefs_tap_and_bucket_have_project_files_for_public_repositories_without_a_forum
    { "homebrew-tap" => "setdef/homebrew-tap", "scoop-bucket" => "setdef/scoop-bucket" }.each do |name, slug|
      project = RepoSetup::ProjectConfig.load(File.expand_path("../../projects/#{name}.yml", __dir__))

      assert_equal [slug, "public", nil, false, false],
                   [project.repository.to_s, project.visibility, project.forum_slug, project.homebrew, project.scoop]
    end
  end

  def test_setdefs_fledge_publishes_through_homebrew_and_scoop
    project = RepoSetup::ProjectConfig.load(File.expand_path("../../projects/fledge.yml", __dir__))

    assert_equal [true, true], [project.homebrew, project.scoop]
  end
end
