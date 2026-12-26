# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"
require "shellwords"

class RepoSetupAuditTest < Minitest::Test
  CONFIG = "forum_url: https://forum.example.com\ncollaborators:\n  widget-bot: maintain\n"
  RIGHT = { "has_wiki" => false, "has_projects" => false, "has_pull_requests" => false, "has_discussions" => false,
            "default_branch" => "trunk", "issue_creation_policy" => "COLLABORATORS_ONLY",
            "private_vulnerability_reporting" => true, "immutable_releases" => true }.freeze

  def setup
    @home = Dir.mktmpdir
    @projects = File.join(@home, "projects")
    FileUtils.mkdir_p(@projects)
    @config = File.join(@home, "github.yml")
    @folders = {}
    write_config
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_config
    folders = @folders.map { |name, path| "  setdef/#{name}: #{path}\n" }.join
    File.write(@config, "#{CONFIG}#{"local_folders:\n#{folders}" unless folders.empty?}")
  end

  def project(name, forum: true, visibility: "public")
    lines = ["github:", "  repository: setdef/#{name}", "  visibility: #{visibility}"]
    lines += ["forum:", "  slug: #{name}"] if forum
    File.write(File.join(@projects, "#{name}.yml"), "#{lines.join("\n")}\n")
    File.join(@projects, "#{name}.yml")
  end

  # A repository in the state the new-repository script leaves one in.
  def tidy(name, rulesets: TAG_RULESETS, **overrides)
    slug = "setdef/#{name}"
    @machine.with_repository(slug, **RIGHT, **overrides)
    rulesets.each { |ruleset| @machine.with_ruleset(slug, ruleset) }
    @machine.branch(slug, "trunk")
    @machine.with_collaborator(slug, "widget-bot", "maintain")
    @machine.with_interaction_limit(slug)
  end

  def run_audit(*argv, machine: @machine, cwd: @home, windows: Gem.win_platform?)
    RepoSetup::AuditCli.new(argv, help: "HELP TEXT\n", default_config: @config, default_projects: @projects, home: @home,
                                  cwd: cwd, out: @out, err: @err, runner: machine, windows: windows).run
  end

  def folder(name) = File.join(@home, "code", "setdef", name)

  def clone(name, branch)
    FileUtils.mkdir_p(File.join(folder(name), ".git"))
    configure_folder(name)
    @machine.with_local_branch(folder(name), branch)
  end

  def configure_folder(name)
    @folders[name] = folder(name)
    write_config
  end

  def test_a_gh_that_never_answers_stops_the_audit_and_names_the_command_and_the_limit
    project("widget")
    File.write(File.join(@home, "hang.rb"), "sleep 30")
    gh = Shellwords.join([RbConfig.ruby, File.join(@home, "hang.rb")])

    assert_equal 1, run_audit("--gh", gh, machine: RepoSetup::CommandRunner.new(timeout: 0.5))

    assert_includes @err.string, "api repos/setdef/widget failed: #{RbConfig.ruby} did not finish within 0.5 seconds, " \
                                 "so the script stopped it"
  end

  def test_a_project_with_no_local_folder_in_the_site_config_is_not_checked_and_says_so
    project("widget")
    tidy("widget")
    FileUtils.mkdir_p(File.join(folder("widget"), ".git"))
    @machine.with_local_branch(folder("widget"), "main")

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string.lines.map(&:chomp), "  not checked: no local folder in github.yml"
    refute(@machine.commands.any? { |c| c.include?("--show-current") })
  end

  def test_a_folder_that_is_configured_but_missing_is_no_drift_and_is_not_reported_as_unchecked
    project("widget")
    tidy("widget")
    configure_folder("widget")

    assert_equal 0, run_audit

    refute_includes @out.string, "not checked"
  end

  def test_on_windows_the_local_root_may_start_with_a_drive_letter
    project("widget")
    tidy("widget")
    File.write(@config, "#{CONFIG}local_root: C:/code\n")

    assert_equal 0, run_audit(windows: true)

    refute_includes @out.string, "not checked"
  end

  def test_off_windows_the_local_root_may_not_start_with_a_drive_letter
    project("widget")
    File.write(@config, "#{CONFIG}local_root: C:/code\n")

    assert_equal 2, run_audit(windows: false)

    assert_includes @err.string, "local_root must be a folder that starts with / or ~/"
  end

  def test_the_local_root_gives_a_folder_to_a_project_the_map_does_not_list
    project("widget")
    tidy("widget")
    File.write(@config, "#{CONFIG}local_root: #{@home}/code\n")
    clone_without_config("widget", "main")

    assert_equal 1, run_audit

    assert_includes @out.string, "branch -m main trunk"
  end

  def clone_without_config(name, branch)
    FileUtils.mkdir_p(File.join(folder(name), ".git"))
    @machine.with_local_branch(folder(name), branch)
  end

  def test_a_local_folder_on_another_branch_is_drift_with_the_rename_command
    project("widget")
    tidy("widget")
    clone("widget", "main")

    assert_equal 1, run_audit

    assert_includes @out.string, "To do: #{folder('widget')} is on the branch main, not trunk. " \
                                 "Rename it: git -C #{Shellwords.escape(folder('widget'))} branch -m main trunk"
    assert_empty @machine.writes
  end

  def test_a_local_folder_on_trunk_has_not_drifted
    project("widget")
    tidy("widget")
    clone("widget", "trunk")

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
  end

  def test_a_missing_local_folder_is_no_drift
    project("widget")
    tidy("widget")

    assert_equal 0, run_audit

    refute(@machine.commands.any? { |c| c.include?("--show-current") })
  end

  def test_each_project_with_a_local_folder_is_checked_apart
    project("widget")
    project("gadget")
    tidy("widget")
    tidy("gadget")
    clone("gadget", "main")

    assert_equal 1, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "branch -m main trunk"
  end

  def test_a_repository_in_the_right_state_has_not_drifted
    project("widget")
    tidy("widget")

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
  end

  def test_every_setting_that_differs_is_reported_and_exits_1
    project("widget")
    tidy("widget", "has_wiki" => true, "has_projects" => true, "has_pull_requests" => true, "has_discussions" => true,
                   "issue_creation_policy" => "ALL")

    assert_equal 1, run_audit

    %w[the\ wiki Projects pull\ requests Discussions].each { |what| assert_match(/#{what}/, @out.string) }
    assert_includes @out.string, "limited who can open issues to collaborators"
  end

  def test_issues_that_are_off_are_drift
    project("widget")
    tidy("widget", "has_issues" => false)

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: turned issues on"
  end

  def test_a_default_branch_that_is_not_trunk_when_trunk_exists_is_drift
    project("widget")
    tidy("widget")
    @machine.repositories["setdef/widget"]["default_branch"] = "main"

    assert_equal 1, run_audit
    assert_includes @out.string, "made trunk the default branch"
  end

  def test_a_repository_with_no_trunk_branch_is_drift_and_names_the_script_to_run_after_the_push
    project("widget")
    @machine.with_repository("setdef/widget", **RIGHT, "default_branch" => "main")
    @machine.branch("setdef/widget", "main")
    @machine.with_collaborator("setdef/widget", "widget-bot", "maintain")

    assert_equal 1, run_audit

    assert_includes @out.string, "  To do: Push trunk (git push -u origin trunk), then run " \
                                 "ruby #{File.expand_path('../..', __dir__)}/github/new_repo_setup/new_repo_setup.rb #{@projects}/widget.yml again; " \
                                 "the run checks that trunk is the default branch and sets it if not (it is main now)."
  end

  def test_the_line_that_says_to_run_the_setup_again_repeats_the_site_file_and_gh_given
    File.write(File.join(@home, "other.yml"), CONFIG)
    project("widget")
    machine = FakeMachine.new(gh: ["my-gh"])
    machine.with_repository("setdef/widget", **RIGHT, "default_branch" => "main")
    machine.branch("setdef/widget", "main")

    assert_equal 1, run_audit("--config", "~/other.yml", "--gh", "my-gh", machine: machine)

    rerun = Shellwords.join(["ruby", "#{File.expand_path('../..', __dir__)}/github/new_repo_setup/new_repo_setup.rb",
                             "--config", File.join(@home, "other.yml"), "--gh", "my-gh", File.join(@projects, "widget.yml")])
    assert_includes @out.string, "then run #{rerun} again;"
  end

  def test_from_1_0_0_on_stable_as_the_default_branch_has_not_drifted
    project("widget")
    tidy("widget")
    @machine.with_tags("setdef/widget", "v1.0.0")
    @machine.branch("setdef/widget", "stable", at_tag: "v1.0.0")
    @machine.repositories["setdef/widget"]["default_branch"] = "stable"

    assert_equal 0, run_audit
    assert_includes @out.string, "widget: nothing has drifted."
  end

  def test_from_1_0_0_on_trunk_as_the_default_branch_is_drift_when_stable_exists
    project("widget")
    tidy("widget")
    @machine.with_tags("setdef/widget", "v1.0.0")
    @machine.branch("setdef/widget", "stable", at_tag: "v1.0.0")

    assert_equal 1, run_audit
    assert_includes @out.string, "made stable the default branch"
  end

  def test_from_1_0_0_on_a_repository_without_stable_is_drift_that_says_what_the_script_would_do
    project("widget")
    tidy("widget")
    @machine.with_tags("setdef/widget", "v1.0.0")

    assert_equal 1, run_audit
    assert_includes @out.string, "Would change: created the stable branch at v1.0.0"
    assert_includes @out.string, "Would change: made stable the default branch"
    assert_empty @machine.writes
  end

  def test_a_stable_branch_behind_the_newest_release_is_drift
    project("widget")
    tidy("widget")
    @machine.repositories["setdef/widget"]["default_branch"] = "stable"
    @machine.with_tags("setdef/widget", "v1.0.0", "v1.1.0").with_tag_at("setdef/widget", "v1.0.0", "c1")
            .with_tag_at("setdef/widget", "v1.1.0", "c2").with_parents("setdef/widget", "c2" => "c1")
    @machine.branch("setdef/widget", "stable", at: "c1")

    assert_equal 1, run_audit
    assert_includes @out.string, "Would change: moved the stable branch forward to v1.1.0 (c2)"
    assert_empty @machine.writes
  end

  def test_a_stable_branch_that_diverged_from_the_newest_release_is_drift_with_a_to_do
    project("widget")
    tidy("widget")
    @machine.repositories["setdef/widget"]["default_branch"] = "stable"
    @machine.with_tag_at("setdef/widget", "v1.0.0", "c1").with_parents("setdef/widget", "c2" => "c0", "c1" => "c0")
    @machine.branch("setdef/widget", "stable", at: "c2")

    assert_equal 1, run_audit
    assert_includes @out.string, "To do: The stable branch and v1.0.0 each have commits the other lacks"
  end

  def test_a_prerelease_tag_leaves_trunk_the_right_default_branch
    project("widget")
    tidy("widget")
    @machine.with_tags("setdef/widget", "v1.0.0-rc.1")

    assert_equal 0, run_audit
  end

  def test_from_1_0_0_on_a_local_folder_on_another_branch_is_not_drift
    project("widget")
    tidy("widget")
    @machine.with_tags("setdef/widget", "v1.0.0")
    @machine.branch("setdef/widget", "stable", at_tag: "v1.0.0")
    @machine.repositories["setdef/widget"]["default_branch"] = "stable"
    clone("widget", "feature")

    assert_equal 0, run_audit
    refute_includes @out.string, "is on the branch"
  end

  def test_a_description_that_differs_from_the_project_file_is_drift
    File.write(project("widget"), "github:\n  repository: setdef/widget\n  visibility: public\n  description: New\n")
    tidy("widget", "description" => "Old")

    assert_equal 1, run_audit

    assert_includes @out.string, "  Would change: set the description to \"New\" (was \"Old\")"
  end

  def test_a_role_that_differs_and_a_collaborator_no_file_lists_are_drift
    project("widget")
    tidy("widget")
    @machine.with_collaborator("setdef/widget", "widget-bot", "admin").with_collaborator("setdef/widget", "carol", "write")

    assert_equal 1, run_audit

    assert_match(/set widget-bot to maintain \(was admin\)/, @out.string)
    assert_match(/carol has the role write/, @out.string)
  end

  def test_on_a_personal_repository_a_role_other_than_push_is_drift_and_the_owner_is_not_reported
    File.write(File.join(@projects, "widget.yml"), "github:\n  repository: a-person/widget\n  visibility: public\n" \
                                                   "forum:\n  slug: widget\n")
    @machine.user = "an-auditor"
    @machine.with_personal_account("a-person").with_repository("a-person/widget", **RIGHT)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset("a-person/widget", ruleset) }
    @machine.branch("a-person/widget", "trunk")
    @machine.with_collaborator("a-person/widget", "a-person", "admin").with_collaborator("a-person/widget", "widget-bot", "write")

    assert_equal 1, run_audit

    assert_includes @out.string, "  To do: The site file lists widget-bot as maintain, but a-person is a personal account"
    refute_includes @out.string, "a-person has the role admin"
  end

  def test_a_pending_invitation_with_the_right_role_is_no_drift_and_is_reminded
    project("widget")
    tidy("widget")
    @machine.repositories["setdef/widget"]["collaborators"].delete("widget-bot")
    @machine.repositories["setdef/widget"]["invitations"]["widget-bot"] = "maintain"

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "To do: widget-bot hasn't accepted the invitation"
  end

  def test_a_public_repository_without_private_vulnerability_reporting_is_drift_and_is_not_changed
    project("widget")
    tidy("widget", "private_vulnerability_reporting" => false)

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: turned private vulnerability reporting on"
    assert_equal false, @machine.repositories["setdef/widget"]["private_vulnerability_reporting"]
  end

  def test_a_private_repository_needs_no_private_vulnerability_reporting
    project("widget", visibility: "private")
    tidy("widget", "private" => true, "private_vulnerability_reporting" => false)

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
  end

  def test_a_state_the_account_may_not_read_is_no_drift_and_is_said_plainly
    project("widget")
    tidy("widget", "private_vulnerability_reporting" => false)
    @machine.fail_with(["gh", "api", "repos/setdef/widget/private-vulnerability-reporting"], "HTTP 403")

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "To do: Private vulnerability reporting was not checked, because GitHub did not " \
                                 "let this account read it."
  end

  def test_immutable_releases_that_are_off_are_drift_and_are_not_changed
    project("widget")
    tidy("widget", "immutable_releases" => false)

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: turned immutable releases on"
    assert_equal false, @machine.repositories["setdef/widget"]["immutable_releases"]
  end

  def test_immutable_releases_an_account_that_is_not_an_admin_cannot_read_are_no_drift_and_are_said_plainly
    project("widget")
    tidy("widget", "immutable_releases" => false, "permissions" => { "admin" => false })

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "To do: Immutable releases were not checked, because only an admin of the " \
                                 "repository can read the setting."
  end

  def test_a_public_repository_whose_comments_are_open_is_drift_and_is_not_changed
    project("widget")
    tidy("widget")
    @machine.with_interaction_limit("setdef/widget", limit: "existing_users", days_left: 90)

    assert_equal 1, run_audit

    assert_match(/Would change: limited who can comment to collaborators for six months \(was existing_users until \d{4}-\d\d-\d\d\)/,
                 @out.string)
    assert_empty @machine.writes
  end

  def test_a_limit_on_comments_that_ends_within_60_days_is_drift_that_gives_the_date
    project("widget")
    tidy("widget")
    @machine.with_interaction_limit("setdef/widget", days_left: 59)

    assert_equal 1, run_audit

    assert_match(/Would change: renewed the limit on comments, which ends \d{4}-\d\d-\d\d, for six months/, @out.string)
  end

  def test_missing_tag_rulesets_are_drift_and_are_not_created
    project("widget")
    tidy("widget", rulesets: [])

    assert_equal 1, run_audit

    assert_includes @out.string, "Would change: created the ruleset \"Release tags\": no one may update or delete a version tag"
    assert_includes @out.string, "Would change: created the ruleset \"Release 1.0.0\""
    assert_empty @machine.repositories["setdef/widget"]["rulesets"]
  end

  def test_rulesets_an_account_cannot_list_are_no_drift_and_are_said_plainly
    project("widget")
    tidy("widget", rulesets: [])
    @machine.fail_with(["gh", "api", "repos/setdef/widget/rulesets?includes_parents=false&per_page=100"],
                       "gh: Not Found (HTTP 404)")

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "To do: The tag rulesets were not checked, because GitHub did not let this " \
                                 "account list the repository's rulesets."
    refute_includes @out.string, "created the ruleset"
  end

  def test_a_bypass_list_an_account_that_is_not_an_admin_cannot_read_is_no_drift_and_is_said_plainly
    project("widget")
    tidy("widget", "permissions" => { "admin" => false })

    assert_equal 0, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_includes @out.string, "To do: Who may bypass the ruleset \"Release 1.0.0\" was not checked, because " \
                                 "only an admin of the repository can read it."
  end

  def test_a_visibility_that_differs_from_the_project_file_is_drift
    project("widget", visibility: "private")
    tidy("widget")

    assert_equal 1, run_audit
    assert_match(/Visibility is public, not private/, @out.string)
  end

  def test_pull_requests_on_are_not_drift_for_a_project_without_a_forum_category
    project("widget", forum: false)
    tidy("widget", "has_pull_requests" => true, "has_discussions" => true)

    assert_equal 0, run_audit
  end

  def test_a_missing_repository_is_drift_and_is_not_created
    project("widget")

    assert_equal 1, run_audit

    assert_includes @out.string, "setdef/widget does not exist on GitHub"
    assert_empty @machine.repositories
  end

  def test_each_project_file_under_the_default_folder_is_checked_and_reported_apart
    project("widget")
    project("gadget")
    tidy("widget")
    tidy("gadget", "has_wiki" => true)

    assert_equal 1, run_audit

    assert_includes @out.string, "setdef/widget: nothing has drifted."
    assert_match(/setdef\/gadget\n.*the wiki/, @out.string)
  end

  def test_project_files_named_on_the_command_line_replace_the_folder
    project("widget")
    tidy("widget")
    only = project("gadget")
    tidy("gadget", "has_wiki" => true)

    assert_equal 1, run_audit(only)
    refute_includes @out.string, "setdef/widget"
  end

  def test_the_audit_never_writes_and_never_touches_the_folder_or_the_forum
    project("widget")
    tidy("widget", "has_wiki" => true, "issue_creation_policy" => "ALL")
    before = Marshal.load(Marshal.dump(@machine.repositories))

    run_audit

    assert_empty @machine.writes
    assert_equal before, @machine.repositories
    assert(@machine.commands.none? { |c| c.first == "git" || c.first == "curl" })
  end

  def test_an_account_the_config_lists_below_admin_may_run_it
    project("widget")
    tidy("widget")

    @machine.user = "widget-bot"

    assert_equal 0, run_audit
  end

  def test_a_failing_command_exits_1_with_its_message
    project("widget")
    @machine.fail_with(["gh", "api", "repos/setdef/widget"], "HTTP 500")

    assert_equal 1, run_audit
    assert_includes @err.string, "HTTP 500"
  end

  def test_bad_usage_exits_2
    assert_equal 2, run_audit
    assert_includes @err.string, "no project files"
    project("widget")
    assert_equal 2, run_audit("--bogus")
    assert_equal 2, run_audit(File.join(@home, "none.yml"))
    File.write(@config, "collaborators: 3\n")
    assert_equal 2, run_audit
  end

  def test_a_relative_config_is_taken_from_the_current_folder
    here = File.join(@home, "here")
    FileUtils.mkdir_p(here)
    File.write(File.join(here, "other.yml"), "collaborators: 3\n")
    project("widget")

    assert_equal 2, run_audit("--config", "other.yml", cwd: here)
    assert_includes @err.string, File.join(here, "other.yml")
  end

  def test_a_config_that_starts_with_a_tilde_is_taken_from_the_home_folder
    File.write(File.join(@home, "other.yml"), "collaborators: 3\n")
    project("widget")

    assert_equal 2, run_audit("--config", "~/other.yml", cwd: File.join(@home, "here"))
    assert_includes @err.string, File.join(@home, "other.yml")
  end

  def test_help_prints_the_man_page_and_exits_0
    assert_equal 0, run_audit("--help")
    assert_equal "HELP TEXT\n", @out.string
  end
end
