# frozen_string_literal: true

require_relative "test_helper"
require_relative "script_runs"

# What new_repo_setup.rb and the audit do for a project whose file says
# `rubygems: true`: the environment `rubygems`, which limits the runs that can
# push the project's gems.
class RubygemsEnvironmentTest < Minitest::Test
  include ScriptRuns

  # The deployment rules of the environment rubygems.
  RULES = [["trunk", "branch"], ["**/release/*", "branch"], ["**/v[0-9]*", "tag"]].freeze
  ENVIRONMENT = "repos/setdef/widget/environments/rubygems"
  RULES_PATH = "#{ENVIRONMENT}/deployment-branch-policies".freeze

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
    @config = File.join(@home, "github.yml")
    @project = File.join(@home, "widget.yml")
    File.write(@config, "collaborators: {}\nlocal_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'widget')}\n")
    write_project
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_project(rubygems: true)
    File.write(@project, "github:\n  repository: #{SLUG}\n  visibility: public\n#{"  rubygems: true\n" if rubygems}")
  end

  def rubygems = @machine.repositories.fetch(SLUG)["environments"]["rubygems"]

  def with_rubygems(**settings)
    settled_repository
    @machine.with_environment(SLUG, "rubygems", policy: RULES_ONLY, rules: RULES, **settings)
  end

  def environment_commands = @machine.commands.select { |argv| argv.any? { _1.include?("environments/") } }

  def test_a_repository_without_the_environment_gets_it_with_its_deployment_rules
    settled_repository

    assert_equal 0, run_setup

    assert_equal [[], 0, RULES_ONLY, RULES, {}], rubygems.values_at("reviewers", "wait_timer", "policy", "rules", "secrets")
    assert_includes @out.string, "Changed: created the environment rubygems\n"
    assert_includes @out.string, "Changed: added the deployment branch rule trunk to the environment rubygems\n"
    assert_includes @out.string, "Changed: added the deployment branch rule **/release/* to the environment rubygems\n"
    assert_includes @out.string, "Changed: added the deployment tag rule **/v[0-9]* to the environment rubygems\n"
  end

  def test_removes_required_reviewers_and_a_wait_timer
    with_rubygems(reviewers: ["someone"], wait_timer: 30)

    assert_equal 0, run_setup

    assert_equal [[], 0, RULES_ONLY], rubygems.values_at("reviewers", "wait_timer", "policy")
    assert_includes @out.string, "Changed: removed the environment rubygems's required reviewers\n"
    assert_includes @out.string, "Changed: turned off the environment rubygems's wait timer\n"
  end

  def test_an_environment_that_is_right_is_left_alone
    with_rubygems

    assert_equal 0, run_setup

    assert_empty(@machine.writes.select { |argv| argv.any? { _1.include?("environments/") } })
    assert_includes @out.string, "Already: the environment rubygems has no required reviewer and no wait timer, and " \
                                 "only the refs that match its deployment rules may use it\n"
  end

  def test_a_rule_the_script_does_not_add_stays_and_is_left_to_do
    with_rubygems
    rubygems["rules"] << %w[main branch]

    assert_equal 0, run_setup

    assert_includes rubygems["rules"], %w[main branch]
    assert_includes @out.string, "To do: The environment rubygems also lets the branch main use it, which " \
                                 "new_repo_setup.rb doesn't add, so it was left as it is. A job that runs for such a " \
                                 "branch can push the project's gems to RubyGems.org"
  end

  def test_the_audit_finds_nothing_when_the_environment_is_right
    with_rubygems

    assert_equal 0, run_audit, @out.string

    assert_equal "setdef/widget: nothing has drifted.\n", @out.string
  end

  def test_the_audit_reports_a_missing_environment_as_drift_and_changes_nothing
    settled_repository

    assert_equal 1, run_audit

    assert_includes @out.string, "  Would change: created the environment rubygems\n"
    assert_empty @machine.writes
  end

  def test_the_audit_reports_each_setting_that_differs_as_drift
    {
      { reviewers: ["someone"] } => "removed the environment rubygems's required reviewers",
      { wait_timer: 5 } => "turned off the environment rubygems's wait timer",
      { policy: nil } => "let only the refs that match its deployment rules use the environment rubygems",
      { rules: RULES.take(2) } => "added the deployment tag rule **/v[0-9]* to the environment rubygems"
    }.each do |setting, change|
      @machine = FakeMachine.new
      @out = StringIO.new
      with_rubygems(**setting)

      assert_equal 1, run_audit, change

      assert_includes @out.string, "  Would change: #{change}\n"
      assert_empty @machine.writes
    end
  end

  def test_the_audit_reports_a_rule_the_script_does_not_add_as_drift
    with_rubygems(rules: RULES + [%w[main branch]])

    assert_equal 1, run_audit

    assert_includes @out.string, "  To do: The environment rubygems also lets the branch main use it"
  end

  def test_neither_script_touches_the_environment_of_a_project_without_the_key
    write_project(rubygems: false)
    settled_repository
    @machine.with_environment(SLUG, "rubygems", reviewers: ["someone"])

    assert_equal 0, run_setup
    assert_equal 0, run_audit

    assert_empty environment_commands
    refute_includes @out.string, "rubygems"
  end

  def test_a_dry_run_for_a_repository_that_does_not_exist_prints_the_calls_and_creates_nothing
    assert_equal 0, run_setup("--dry-run")

    assert_includes @out.string, "Would run: gh api -X PUT #{ENVIRONMENT} "
    assert_includes @out.string, "Would run: gh api -X POST #{RULES_PATH} -f name\\=trunk -f type\\=branch\n"
    assert_includes @out.string, "Would change: created the environment rubygems\n"
    assert_empty @machine.repositories
  end

  def test_a_failed_environment_change_says_how_to_set_it_up_by_hand
    settled_repository
    @machine.fail_with(["gh", "api", "-X", "PUT", ENVIRONMENT], "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Environments, open rubygems " \
                                 "(click New environment to create it), clear Required reviewers and Wait timer"
    assert_includes @err.string, "add the branch rules trunk and **/release/* and the tag rule **/v[0-9]*."
  end

  def test_a_failed_deployment_rule_says_how_to_set_it_up_by_hand
    settled_repository
    @machine.fail_with(["gh", "api", "-X", "POST", RULES_PATH], "gh: Validation Failed (HTTP 422)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Environments, open rubygems"
  end
end
