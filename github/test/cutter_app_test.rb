# frozen_string_literal: true

require_relative "test_helper"

# What new_repo_setup.rb and the audit do for a project whose file says
# `cutter_app: true`: the settings that setdef/Cutter's GitHub App needs.
class CutterAppTest < Minitest::Test
  SLUG = "setdef/widget"
  APP_ID = 123_456
  CONFIG = "collaborators: {}\n"
  # The settings a repository has once the script has run, apart from the App's.
  SETTLED = { "private_vulnerability_reporting" => true, "immutable_releases" => true, "has_wiki" => false,
              "has_projects" => false, "has_discussions" => true, "default_branch" => "trunk",
              "issue_creation_policy" => "COLLABORATORS_ONLY" }.freeze

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
    @config = File.join(@home, "github.yml")
    @project = File.join(@home, "widget.yml")
    write_config
    write_project
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_config(extra = "app_id: #{APP_ID}\n")
    File.write(@config, "#{CONFIG}#{extra}local_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'widget')}\n")
  end

  def write_project(cutter_app: true)
    File.write(@project, "github:\n  repository: #{SLUG}\n  visibility: public\n#{"  cutter_app: true\n" if cutter_app}")
  end

  def run_setup(*argv)
    RepoSetup::Cli.new([*argv, @project], help: "", default_config: @config, home: @home, cwd: @home,
                                          out: @out, err: @err, runner: @machine).run
  end

  def run_audit
    RepoSetup::AuditCli.new([@project], help: "", default_config: @config, default_projects: @home, home: @home,
                                        cwd: @home, out: @out, err: @err, runner: @machine).run
  end

  # A repository with every setting the script gives one, apart from the App's.
  def settled_repository
    @machine.with_repository(SLUG, **SETTLED)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(SLUG, ruleset) }
    @machine.branch(SLUG, "trunk")
  end

  def variables = @machine.repositories.fetch(SLUG)["variables"]

  def test_a_project_that_does_not_ask_for_the_app_gets_none_of_its_settings_and_needs_no_app_id
    write_project(cutter_app: false)
    write_config("")
    settled_repository

    assert_equal 0, run_setup

    refute(@machine.commands.any? { |argv| argv.join(" ").include?("actions/variables") })
  end

  def test_a_project_that_asks_for_the_app_with_no_app_id_in_the_site_file_exits_2_before_changing_anything
    write_config("")

    assert_equal 2, run_setup

    assert_includes @err.string, "#{@config} has no app_id"
    assert_empty @machine.writes
  end

  def test_sets_the_app_id_as_a_repository_variable_when_it_is_missing
    settled_repository

    assert_equal 0, run_setup

    assert_equal({ "RELEASE_APP_ID" => "123456" }, variables)
    assert_includes @out.string, "Changed: set the repository variable RELEASE_APP_ID to 123456\n"
  end

  def test_replaces_a_variable_that_holds_another_id
    settled_repository
    variables["RELEASE_APP_ID"] = "999"

    assert_equal 0, run_setup

    assert_equal "123456", variables["RELEASE_APP_ID"]
    assert_includes @out.string, "Changed: set the repository variable RELEASE_APP_ID to 123456 (was 999)\n"
  end

  def test_leaves_a_variable_that_holds_the_id
    settled_repository
    variables["RELEASE_APP_ID"] = "123456"

    assert_equal 0, run_setup

    assert_includes @out.string, "Already: the repository variable RELEASE_APP_ID is 123456\n"
    refute(@machine.writes.any? { |argv| argv.join(" ").include?("actions/variables") })
  end

  def test_a_dry_run_for_a_repository_that_does_not_exist_says_it_would_create_the_variable
    assert_equal 0, run_setup("--dry-run")

    assert_includes @out.string, "Would run: gh api -X POST repos/setdef/widget/actions/variables -f name\\=RELEASE_APP_ID " \
                                 "-f value\\=123456\n"
    assert_includes @out.string, "Would change: set the repository variable RELEASE_APP_ID to 123456\n"
  end

  def test_a_failed_variable_change_says_where_to_set_it_by_hand
    settled_repository
    @machine.fail_with(%w[gh api -X POST repos/setdef/widget/actions/variables], "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Secrets and variables, Actions, " \
                                 "Variables, set the repository variable RELEASE_APP_ID to 123456."
  end

  def test_the_audit_reports_a_missing_or_differing_variable_as_drift
    settled_repository
    variables["RELEASE_APP_ID"] = "999"

    assert_equal 1, run_audit

    assert_includes @out.string, "  Would change: set the repository variable RELEASE_APP_ID to 123456 (was 999)\n"
    assert_equal "999", variables["RELEASE_APP_ID"]
  end

  def test_the_audit_finds_nothing_when_every_setting_the_app_needs_is_right
    settled_repository
    variables["RELEASE_APP_ID"] = "123456"

    assert_equal 0, run_audit, @out.string

    assert_equal "setdef/widget: nothing has drifted.\n", @out.string
  end

  def test_the_audit_with_no_app_id_for_a_project_that_asks_for_the_app_exits_2
    write_config("")
    settled_repository

    assert_equal 2, run_audit

    assert_includes @err.string, "#{@config} has no app_id"
  end
end
