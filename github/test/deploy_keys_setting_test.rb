# frozen_string_literal: true

require_relative "test_helper"
require_relative "script_runs"
require "shellwords"

# What new_repo_setup.rb and the audit do about an organization that doesn't
# allow deploy keys, for a project whose file says `homebrew: true` or
# `scoop: true`.
class DeployKeysSettingTest < Minitest::Test
  include ScriptRuns

  ORGANIZATION = "orgs/setdef"
  PATCH = Shellwords.join(["gh", "api", "-X", "PATCH", ORGANIZATION, "-F", "deploy_keys_enabled_for_repositories=true"]).freeze

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
    @config = File.join(@home, "github.yml")
    @project = File.join(@home, "widget.yml")
    File.write(@config, "collaborators: {}\nlocal_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'widget')}\n")
    write_project("homebrew: true")
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_project(*keys)
    File.write(@project, "github:\n  repository: #{SLUG}\n  visibility: public\n#{keys.map { "  #{_1}\n" }.join}")
  end

  def refusing_organization
    settled_repository
    @machine.with_deploy_keys_setting("setdef", false).with_organization_owned("setdef")
  end

  def organization_commands = @machine.commands.select { |argv| argv.any? { _1.include?("orgs/") } }

  def test_an_owner_allows_deploy_keys_and_is_told_first_what_that_lets_people_do
    refusing_organization

    assert_equal 0, run_setup

    assert_equal true, @machine.deploy_keys_settings["setdef"]
    assert_includes @out.string, "Changed: allowed deploy keys in the organization setdef\n"
    warning = @err.string.index("Whoever administers a repository of setdef can then add a deploy key to that " \
                                "repository, and such a key doesn't end.")
    assert warning, @err.string
    assert_operator warning, :<, @err.string.index("About to run: #{PATCH}")
  end

  def test_a_project_that_publishes_to_a_scoop_bucket_needs_deploy_keys_too
    write_project("scoop: true")
    refusing_organization

    assert_equal 0, run_setup

    assert_equal true, @machine.deploy_keys_settings["setdef"]
  end

  def test_an_organization_that_allows_deploy_keys_is_left_alone
    settled_repository
    @machine.with_deploy_keys_setting("setdef", true)

    assert_equal 0, run_setup

    assert_includes @out.string, "Already: the organization setdef allows deploy keys\n"
    assert_empty(@machine.writes.select { |argv| argv.include?(ORGANIZATION) })
    refute_includes @err.string, "such a key doesn't end"
  end

  def test_a_setting_that_github_leaves_out_is_not_checked
    settled_repository

    assert_equal 0, run_setup
    assert_equal 0, run_audit, @out.string

    assert_includes @out.string, "To do: Whether the organization setdef allows deploy keys was not checked, because " \
                                 "GitHub shows that only to an owner of the organization."
    assert_includes @out.string, "gh auth refresh -h github.com -s admin:org"
    assert_includes @out.string, PATCH
    assert_empty(@machine.writes.select { |argv| argv.include?(ORGANIZATION) })
  end

  def test_a_refusal_shown_to_an_account_that_is_not_an_owner_is_not_checked
    settled_repository
    @machine.with_deploy_keys_setting("setdef", false)

    assert_equal 0, run_setup
    assert_equal 0, run_audit, @out.string

    assert_includes @out.string, "Whether the organization setdef allows deploy keys was not checked"
    assert_empty(@machine.writes.select { |argv| argv.include?(ORGANIZATION) })
  end

  def test_a_dry_run_says_what_it_would_change_and_changes_nothing
    refusing_organization

    assert_equal 0, run_setup("--dry-run")

    assert_includes @out.string, "Would run: gh api -X PATCH #{ORGANIZATION} "
    assert_includes @out.string, "Would change: allowed deploy keys in the organization setdef\n"
    assert_equal false, @machine.deploy_keys_settings["setdef"]
    refute_includes @err.string, "such a key doesn't end"
  end

  def test_the_audit_reports_an_organization_that_refuses_deploy_keys_as_drift
    refusing_organization

    assert_equal 1, run_audit

    assert_includes @out.string, "  Would change: allowed deploy keys in the organization setdef\n"
    assert_empty @machine.writes
  end

  def test_a_failed_change_says_how_an_owner_makes_it_by_hand
    refusing_organization
    @machine.fail_with(["gh", "api", "-X", "PATCH", ORGANIZATION], "gh: Validation Failed (HTTP 422)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand, as an owner of setdef: in the organization's Settings, under " \
                                 "Member privileges, Deploy keys, click Enabled, then Save. Or run: #{PATCH}"
  end

  def test_a_personal_account_has_no_such_setting
    @machine.with_personal_account("setdef")
    settled_repository

    assert_equal 0, run_setup

    assert_empty organization_commands
    refute_includes @out.string, "deploy key"
  end

  def test_neither_script_says_anything_about_it_for_a_project_that_publishes_to_neither
    write_project("homebrew: false")
    refusing_organization

    assert_equal 0, run_setup
    assert_equal 0, run_audit, @out.string

    assert_empty organization_commands
    refute_includes @out.string + @err.string, "deploy key"
  end
end
