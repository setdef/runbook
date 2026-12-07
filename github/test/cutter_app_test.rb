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

  # The deployment rules the release environment gets.
  RULES = [["trunk", "branch"], ["**/release/*", "branch"], ["**/v[0-9]*", "tag"]].freeze
  # The deployment branch policy that lets only the refs its rules match use an environment.
  RULES_ONLY = { "protected_branches" => false, "custom_branch_policies" => true }.freeze

  # A repository with every setting the script gives one, the App's included.
  def settled_app
    settled_repository
    variables["RELEASE_APP_ID"] = APP_ID.to_s
    @machine.with_environment(SLUG, "release", policy: RULES_ONLY, rules: RULES)
  end

  def variables = @machine.repositories.fetch(SLUG)["variables"]

  def release = @machine.repositories.fetch(SLUG)["environments"]["release"]

  # The writes sent to an API path that matches `pattern`, a Regexp.
  def writes_to(pattern) = @machine.writes.select { |argv| argv.any? { |arg| arg.match?(pattern) } }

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
    settled_app

    assert_equal 0, run_audit, @out.string

    assert_equal "setdef/widget: nothing has drifted.\n", @out.string
  end

  def test_the_audit_with_no_app_id_for_a_project_that_asks_for_the_app_exits_2
    write_config("")
    settled_repository

    assert_equal 2, run_audit

    assert_includes @err.string, "#{@config} has no app_id"
  end

  def test_creates_the_release_environment_with_its_deployment_rules
    settled_repository

    assert_equal 0, run_setup

    assert_equal({ "reviewers" => [], "wait_timer" => 0, "policy" => RULES_ONLY, "rules" => RULES }, release)
    assert_includes @out.string, "Changed: created the environment release\n"
    assert_includes @out.string, "Changed: added the deployment branch rule **/release/* to the environment release\n"
    assert_includes @out.string, "Changed: added the deployment tag rule **/v[0-9]* to the environment release\n"
  end

  def test_adds_the_rules_an_environment_that_allows_only_trunk_lacks
    settled_repository
    @machine.with_environment(SLUG, "release", policy: RULES_ONLY, rules: [%w[trunk branch]])

    assert_equal 0, run_setup

    assert_equal RULES, release["rules"]
    assert_includes @out.string, "Already: the environment release lets the branch trunk use it\n"
    assert_includes @out.string, "Already: the environment release has no required reviewer and no wait timer"
    assert_empty writes_to(%r{/environments/release\z})
    assert_equal 2, writes_to(/deployment-branch-policies/).size
  end

  def test_removes_required_reviewers_and_a_wait_timer_and_keeps_the_rules_only_policy
    settled_repository
    @machine.with_environment(SLUG, "release", reviewers: ["someone"], wait_timer: 30, policy: RULES_ONLY, rules: RULES)

    assert_equal 0, run_setup

    assert_equal [[], 0, RULES_ONLY], release.values_at("reviewers", "wait_timer", "policy")
    assert_includes @out.string, "Changed: removed the environment release's required reviewers\n"
    assert_includes @out.string, "Changed: turned off the environment release's wait timer\n"
    refute_includes @out.string, "let only the refs"
  end

  def test_an_environment_that_every_ref_may_use_gets_the_rules_only_policy
    settled_repository
    @machine.with_environment(SLUG, "release")

    assert_equal 0, run_setup

    assert_equal [RULES_ONLY, RULES], release.values_at("policy", "rules")
    assert_includes @out.string, "Changed: let only the refs that match its deployment rules use the environment release\n"
  end

  def test_leaves_a_rule_it_does_not_add_and_says_so_and_the_audit_counts_it_as_drift
    settled_app
    release["rules"] << %w[main branch]

    assert_equal 0, run_setup
    assert_includes @out.string, "To do: The environment release also lets the branch main use it, which new_repo_setup.rb " \
                                 "doesn't add, so it was left as it is."
    assert_includes release["rules"], %w[main branch]

    @out.truncate(0)
    @out.rewind
    assert_equal 1, run_audit
    assert_includes @out.string, "  To do: The environment release also lets the branch main use it"
  end

  def test_a_dry_run_for_a_repository_that_does_not_exist_says_it_would_create_the_environment_and_its_rules
    assert_equal 0, run_setup("--dry-run")

    assert_includes @out.string, "Would run: gh api -X PUT repos/setdef/widget/environments/release " \
                                 "-F deployment_branch_policy\\[protected_branches\\]\\=false " \
                                 "-F deployment_branch_policy\\[custom_branch_policies\\]\\=true\n"
    assert_includes @out.string, "Would run: gh api -X POST repos/setdef/widget/environments/release/deployment-branch-policies " \
                                 "-f name\\=\\*\\*/v\\[0-9\\]\\* -f type\\=tag\n"
  end

  def test_a_failed_environment_change_says_how_to_set_it_up_by_hand
    settled_repository
    @machine.fail_with(%w[gh api -X PUT repos/setdef/widget/environments/release], "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Environments, open release"
    assert_includes @err.string, "add the branch rules trunk and **/release/* and the tag rule **/v[0-9]*."
  end

  def test_the_audit_reports_the_rules_an_environment_lacks_as_drift_and_changes_nothing
    settled_app
    release["rules"] = [%w[trunk branch]]

    assert_equal 1, run_audit

    assert_includes @out.string, "  Would change: added the deployment tag rule **/v[0-9]* to the environment release\n"
    assert_equal [%w[trunk branch]], release["rules"]
  end

  # GitHub matches a deployment rule against the run's ref with File.fnmatch, in
  # which "Wildcard characters will not match /"
  # (https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments).
  def test_the_rules_let_trunk_every_release_branch_and_every_version_tag_use_the_environment_and_nothing_else
    allowed = ->(ref, type) { RepoSetup::ReleaseEnvironment::RULES.any? { |p, t| t == type && File.fnmatch(p, ref, File::FNM_PATHNAME) } }

    %w[trunk release/1.0 invoice/release/1.0 gems/invoice/release/1.0].each { |ref| assert allowed.call(ref, "branch"), ref }
    %w[main release prerelease/1.0 release/1.0/x bisect/abc].each { |ref| refute allowed.call(ref, "branch"), ref }
    %w[v1.2.3 invoice/v1.2.3 v1.0.0].each { |ref| assert allowed.call(ref, "tag"), ref }
    %w[vendor-2 trunk release/1.0].each { |ref| refute allowed.call(ref, "tag"), ref }
  end
end
