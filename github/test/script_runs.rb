# frozen_string_literal: true

# Runs new_repo_setup.rb and the audit on one project file, against a
# FakeMachine, for a test that sets @home, @config, @project, @machine, @out,
# and @err.
module ScriptRuns
  SLUG = "setdef/widget"
  # The settings a repository has once the script has run, apart from those
  # that only some project files ask for.
  SETTLED = { "private_vulnerability_reporting" => true, "immutable_releases" => true, "has_wiki" => false,
              "has_projects" => false, "has_discussions" => true, "default_branch" => "trunk",
              "issue_creation_policy" => "COLLABORATORS_ONLY" }.freeze
  # The deployment branch policy that lets only the refs an environment's rules
  # match use it.
  RULES_ONLY = { "protected_branches" => false, "custom_branch_policies" => true }.freeze

  def run_setup(*argv)
    RepoSetup::Cli.new([*argv, @project], help: "", default_config: @config, home: @home, cwd: @home,
                                          out: @out, err: @err, runner: @machine).run
  end

  def run_audit
    RepoSetup::AuditCli.new([@project], help: "", default_config: @config, default_projects: @home, home: @home,
                                        cwd: @home, out: @out, err: @err, runner: @machine).run
  end

  # A repository with every setting the script gives each one.
  def settled_repository
    @machine.with_repository(SLUG, **SETTLED).with_interaction_limit(SLUG)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(SLUG, ruleset) }
    @machine.branch(SLUG, "trunk")
  end
end
