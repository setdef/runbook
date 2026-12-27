# frozen_string_literal: true

require_relative "test_helper"

# What new_repo_setup.rb and the audit do for a project whose file says
# `pages: actions`: a GitHub Pages site that a GitHub Actions workflow builds.
class PagesSiteTest < Minitest::Test
  SLUG = "setdef/widget"
  CONFIG = "collaborators: {}\n"
  # The settings a repository has once the script has run, apart from its Pages site.
  SETTLED = { "private_vulnerability_reporting" => true, "immutable_releases" => true, "has_wiki" => false,
              "has_projects" => false, "has_discussions" => true, "default_branch" => "trunk",
              "issue_creation_policy" => "COLLABORATORS_ONLY" }.freeze
  READ = ["gh", "api", "repos/setdef/widget/pages"].freeze
  CREATE = ["gh", "api", "-X", "POST", "repos/setdef/widget/pages", "-f", "build_type=workflow"].freeze
  UPDATE = ["gh", "api", "-X", "PUT", "repos/setdef/widget/pages", "-f", "build_type=workflow"].freeze
  # The deployment branch policy that lets only the refs an environment's rules match use it.
  RULES_ONLY = { "protected_branches" => false, "custom_branch_policies" => true }.freeze
  # The deployment rules of the environment github-pages: trunk and every version tag.
  PAGES_RULES = [%w[trunk branch], ["**/v[0-9]*", "tag"]].freeze

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
    @config = File.join(@home, "github.yml")
    @project = File.join(@home, "widget.yml")
    File.write(@config, "#{CONFIG}local_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'widget')}\n")
    write_project
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_project(pages: "actions")
    File.write(@project, "github:\n  repository: #{SLUG}\n  visibility: public\n#{"  pages: #{pages}\n" if pages}")
  end

  def run_setup(*argv)
    RepoSetup::Cli.new([*argv, @project], help: "", default_config: @config, home: @home, cwd: @home,
                                          out: @out, err: @err, runner: @machine).run
  end

  def run_audit
    RepoSetup::AuditCli.new([@project], help: "", default_config: @config, default_projects: @home, home: @home,
                                        cwd: @home, out: @out, err: @err, runner: @machine).run
  end

  # A repository with every setting the script gives one, apart from its Pages site.
  def settled_repository
    @machine.with_repository(SLUG, **SETTLED).with_interaction_limit(SLUG)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(SLUG, ruleset) }
    @machine.branch(SLUG, "trunk")
  end

  def site = @machine.repositories.fetch(SLUG)["pages"]

  def pages_environment = @machine.repositories.fetch(SLUG)["environments"]["github-pages"]

  def test_a_repository_without_a_site_gets_one_that_a_workflow_builds
    settled_repository

    assert_equal 0, run_setup

    assert_includes @machine.writes, CREATE
    assert_equal "workflow", site["build_type"]
    assert_includes @out.string, "Changed: created the GitHub Pages site, built by a GitHub Actions workflow"
  end

  def test_a_site_that_a_workflow_builds_is_left_alone
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")

    assert_equal 0, run_setup

    assert_empty(@machine.writes.select { |argv| argv.include?("repos/setdef/widget/pages") })
    assert_includes @out.string, "Already: GitHub Pages is built by a GitHub Actions workflow"
  end

  def test_a_site_that_github_builds_from_a_branch_is_switched_to_a_workflow
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy", branch: "gh-pages")

    assert_equal 0, run_setup

    assert_includes @machine.writes, UPDATE
    assert_equal "workflow", site["build_type"]
    assert_includes @out.string,
                    "Changed: switched the GitHub Pages site to a GitHub Actions workflow (was legacy, from the branch gh-pages)"
  end

  def test_a_site_with_no_build_type_is_switched_to_a_workflow
    settled_repository
    @machine.with_pages_site(SLUG, build_type: nil)

    assert_equal 0, run_setup

    assert_includes @machine.writes, UPDATE
    assert_includes @out.string, "(was unset, from the branch gh-pages)"
  end

  def test_a_new_repository_gets_the_site_after_it_is_created
    assert_equal 0, run_setup

    assert_equal "workflow", site["build_type"]
  end

  def test_a_dry_run_prints_the_call_and_creates_nothing
    settled_repository

    assert_equal 0, run_setup("--dry-run")

    assert_nil site
    assert_includes @out.string, "Would run: gh api -X POST repos/setdef/widget/pages -f build_type\\=workflow"
    assert_includes @out.string, "Would change: created the GitHub Pages site, built by a GitHub Actions workflow"
  end

  def test_a_dry_run_prints_the_update_and_switches_nothing
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy")

    assert_equal 0, run_setup("--dry-run")

    assert_equal "legacy", site["build_type"]
    assert_includes @out.string, "Would run: gh api -X PUT repos/setdef/widget/pages -f build_type\\=workflow"
  end

  def test_a_project_without_the_key_makes_and_asks_nothing_about_pages
    write_project(pages: nil)
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy")

    assert_equal 0, run_setup

    assert_equal "legacy", site["build_type"]
    assert_empty(@machine.commands.select { |argv| argv.include?("repos/setdef/widget/pages") })
    refute_includes @out.string, "Pages"
  end

  def test_a_refused_create_prints_the_place_in_settings_and_exits_1
    settled_repository
    @machine.fail_with(CREATE, "gh: Validation Failed (HTTP 422)")

    assert_equal 1, run_setup

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Pages, set Source to \"GitHub Actions\"."
  end

  def test_a_refused_update_prints_the_place_in_settings_and_exits_1
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy")
    @machine.fail_with(UPDATE, "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_setup

    assert_includes @err.string, "under Pages, set Source to \"GitHub Actions\""
  end

  def test_the_audit_reports_a_missing_site_as_drift
    settled_repository

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: created the GitHub Pages site, built by a GitHub Actions workflow"
    assert_empty @machine.writes
  end

  def test_the_audit_reports_a_site_that_github_builds_from_a_branch_as_drift
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy")

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: switched the GitHub Pages site to a GitHub Actions workflow"
  end

  def test_a_project_with_a_site_gets_the_environment_github_pages_with_rules_for_trunk_and_version_tags
    settled_repository

    assert_equal 0, run_setup

    environment = pages_environment
    assert_equal RULES_ONLY, environment["policy"]
    assert_equal PAGES_RULES, environment["rules"]
    assert_includes @out.string, "Changed: created the environment github-pages"
    assert_includes @out.string, "Changed: added the deployment tag rule **/v[0-9]* to the environment github-pages"
  end

  def test_adds_the_rules_an_environment_that_github_made_for_the_site_lacks_and_keeps_its_other_rules
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")
    @machine.with_environment(SLUG, "github-pages", policy: RULES_ONLY, rules: [%w[main branch]])

    assert_equal 0, run_setup

    assert_equal [%w[main branch], *PAGES_RULES], pages_environment["rules"]
    assert_includes @out.string, "To do: The environment github-pages also lets the branch main use it"
  end

  def test_an_environment_that_every_ref_may_use_gets_the_rules_only_policy
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")
    @machine.with_environment(SLUG, "github-pages", rules: PAGES_RULES)

    assert_equal 0, run_setup

    assert_equal RULES_ONLY, pages_environment["policy"]
    assert_includes @out.string,
                    "Changed: let only the refs that match its deployment rules use the environment github-pages"
  end

  def test_the_environments_required_reviewers_and_wait_timer_stay_as_a_person_set_them
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")
    @machine.with_environment(SLUG, "github-pages", reviewers: ["someone"], wait_timer: 30, policy: RULES_ONLY,
                                                    rules: PAGES_RULES)

    assert_equal 0, run_setup
    assert_equal 0, run_audit

    assert_equal [["someone"], 30], pages_environment.values_at("reviewers", "wait_timer")
    assert_empty(@machine.writes.select { |argv| argv.any? { _1.include?("environments/") } })
  end

  def test_the_audit_reports_the_rules_the_environment_lacks_as_drift_and_changes_nothing
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")
    @machine.with_environment(SLUG, "github-pages", policy: RULES_ONLY, rules: [%w[trunk branch]])

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: added the deployment tag rule **/v[0-9]* to the environment github-pages"
    assert_empty @machine.writes
  end

  def test_the_audit_finds_nothing_when_a_workflow_builds_the_site
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "workflow")
    @machine.with_environment(SLUG, "github-pages", policy: RULES_ONLY, rules: PAGES_RULES)

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
  end

  def test_the_audit_ignores_the_site_of_a_project_without_the_key
    write_project(pages: nil)
    settled_repository
    @machine.with_pages_site(SLUG, build_type: "legacy")

    assert_equal 0, run_audit

    assert_empty(@machine.commands.select { |argv| argv.include?("repos/setdef/widget/pages") })
  end
end
