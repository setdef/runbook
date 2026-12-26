# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"
require "shellwords"

class RepoSetupCliTest < Minitest::Test
  SLUG = "setdef/widget"
  FORUM = "https://forum.example.com"
  ROOT = File.expand_path("../..", __dir__)
  CONFIG = "forum_url: #{FORUM}\ncollaborators:\n  widget-bot: maintain\n"
  # The settings a repository has once the script has run, for tests about something else.
  SETTLED = { "private_vulnerability_reporting" => true, "immutable_releases" => true }.freeze

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new.with_forum_category(FORUM, "widget")
    @config = File.join(@home, "github.yml")
    write_config(CONFIG)
    write_project
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  # Writes the site config, with the folder of the widget project appended.
  def write_config(yaml, folders: "local_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'setdef', 'widget')}\n")
    File.write(@config, "#{yaml}#{folders}")
  end

  # Writes the project file that run_cli reads.
  def write_project(visibility: "public", description: nil, forum: false, github: true, repository: SLUG)
    lines = []
    lines += ["github:", "  repository: #{repository}", "  visibility: #{visibility}"] if github
    lines << "  description: #{description}" if description && github
    lines += ["forum:", "  slug: widget", "  name: Widget"] if forum
    @project = File.join(@home, "widget.yml")
    File.write(@project, "#{lines.join("\n")}\n")
  end

  def run_cli(*argv, machine: @machine, project: @project, cwd: @home, windows: Gem.win_platform?)
    RepoSetup::Cli.new([*argv, *project], help: "HELP TEXT\n", default_config: @config, home: @home, cwd: cwd,
                                          out: @out, err: @err, runner: machine, windows: windows).run
  end

  def repo = @machine.repositories.fetch(SLUG)

  # A repository with every setting the script gives one, for tests about something else.
  def settled_repository(**overrides)
    @machine.with_repository(SLUG, **SETTLED, **overrides)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(SLUG, ruleset) }
    @machine.with_interaction_limit(SLUG)
  end
  def folder = File.join(@home, "code", "setdef", "widget")

  def test_creates_a_missing_public_repository_and_applies_every_setting
    write_project(description: "A widget", forum: true)
    assert_equal 0, run_cli

    assert_equal false, repo["private"]
    assert_equal "A widget", repo["description"]
    assert_equal false, repo["has_wiki"]
    assert_equal false, repo["has_projects"]
    assert_equal false, repo["has_pull_requests"]
    assert_equal "COLLABORATORS_ONLY", repo["issue_creation_policy"]
    assert_equal "collaborators_only", @machine.interaction_limit(SLUG)["limit"]
    assert_equal false, repo["has_discussions"]
  end

  def test_creates_a_private_repository
    write_project(visibility: "private")

    assert_equal 0, run_cli

    assert_equal true, repo["private"]
  end

  def test_makes_the_folder_runs_git_init_and_sets_origin
    run_cli

    assert File.directory?(File.join(folder, ".git"))
    assert_includes @machine.commands, ["git", "init", "-b", "trunk", folder]
    assert_equal "git@github.com:setdef/widget.git", @machine.remotes[folder]
  end

  def test_a_folder_in_the_site_config_may_start_with_a_tilde_for_the_home_folder
    write_config(CONFIG, folders: "local_folders:\n  setdef/Widget: ~/code/w\n")

    assert_equal 0, run_cli

    assert File.directory?(File.join(@home, "code", "w", ".git"))
  end

  def test_on_windows_a_folder_in_the_site_config_may_start_with_a_drive_letter
    write_config(CONFIG, folders: "local_root: C:/Users/you/code\n")

    assert_equal 0, run_cli("--dry-run", windows: true)

    assert_includes @out.string, "Would run: git init -b trunk C:/Users/you/code/setdef/widget"
  end

  def test_off_windows_a_folder_in_the_site_config_may_not_start_with_a_drive_letter
    write_config(CONFIG, folders: "local_root: C:/Users/you/code\n")

    assert_equal 2, run_cli("--dry-run", windows: false)

    assert_includes @err.string, "local_root must be a folder that starts with / or ~/"
  end

  def test_the_local_root_holds_the_folder_of_a_project_the_map_does_not_list
    write_config(CONFIG, folders: "local_root: #{@home}/src\nlocal_folders:\n  setdef/other: /nowhere\n")

    assert_equal 0, run_cli

    assert File.directory?(File.join(@home, "src", "setdef", "widget", ".git"))
  end

  def test_no_folder_in_the_site_config_and_no_path_exits_2_before_changing_anything
    write_config(CONFIG, folders: "")

    assert_equal 2, run_cli

    assert_includes @err.string, "no local folder for setdef/widget in #{@config}"
    assert_includes @err.string, "--path"
    assert_empty @machine.writes
  end

  def test_a_path_option_with_no_folder_in_the_site_config_is_enough
    write_config(CONFIG, folders: "")
    other = File.join(@home, "elsewhere", "w")

    assert_equal 0, run_cli("--path", other)

    assert File.directory?(File.join(other, ".git"))
  end

  def test_a_path_option_replaces_the_default_folder
    other = File.join(@home, "elsewhere", "w")

    run_cli("--path", other)

    assert File.directory?(File.join(other, ".git"))
    refute File.exist?(folder)
  end

  def test_running_twice_changes_nothing_the_second_time_and_says_so
    write_project(forum: true)
    run_cli
    snapshot = Marshal.load(Marshal.dump([@machine.repositories, @machine.remotes]))
    @machine.writes.clear
    @out.truncate(0)
    @out.rewind

    assert_equal 0, run_cli

    assert_empty @machine.writes
    assert_equal snapshot, [@machine.repositories, @machine.remotes]
    assert_includes @out.string, "Nothing to change."
  end

  def test_the_report_names_each_setting_with_a_verb_that_agrees_with_it
    write_project(forum: true)
    run_cli
    @out.truncate(0)
    @out.rewind

    run_cli

    assert_includes @out.string, "Already: the wiki is off"
    assert_includes @out.string, "Already: Projects are off"
    assert_includes @out.string, "Already: pull requests are off"
    assert_includes @out.string, "Already: issues are on"
  end

  def test_issues_that_are_off_are_turned_on
    write_project(forum: true)
    @machine.with_repository(SLUG, "has_issues" => false)

    assert_equal 0, run_cli

    assert_equal true, repo["has_issues"]
    assert_includes @out.string, "Changed: turned issues on"
  end

  def test_the_first_run_does_not_say_nothing_to_change
    run_cli

    refute_includes @out.string, "Nothing to change."
    assert_includes @out.string, "created"
  end

  def test_an_existing_repository_is_not_created_and_only_differing_settings_are_sent
    write_project(forum: true)
    @machine.with_repository(SLUG, "has_wiki" => false, "has_projects" => false)

    assert_equal 0, run_cli

    refute(@machine.commands.any? { |c| c[1, 2] == %w[repo create] })
    patches = @machine.commands.select { |c| c.include?("PATCH") }
    assert_equal 1, patches.size
    assert_equal false, repo["has_pull_requests"]
  end

  def test_an_existing_repository_keeps_its_visibility_and_the_report_says_so
    @machine.with_repository(SLUG, "private" => true)

    assert_equal 0, run_cli

    assert_equal true, repo["private"]
    assert_match(/visibility.*private.*not changed/i, @out.string)
  end

  def test_description_is_applied_to_an_existing_repository_only_when_given
    @machine.with_repository(SLUG, "description" => "Old")

    run_cli
    assert_equal "Old", repo["description"]

    write_project(description: "New")
    run_cli
    assert_equal "New", repo["description"]
  end

  def test_a_description_that_differs_is_reported_as_a_change
    @machine.with_repository(SLUG, "description" => "Old")
    write_project(description: "New")

    run_cli

    assert_includes @out.string, "Changed: set the description to \"New\" (was \"Old\")"
  end

  def test_discussions_are_turned_on_with_the_issue_limit_when_there_is_no_forum_category
    @machine.with_repository(SLUG, "has_discussions" => false)

    run_cli

    assert_equal true, repo["has_discussions"]
    assert_equal "COLLABORATORS_ONLY", repo["issue_creation_policy"]
  end

  def test_discussions_are_turned_off_when_the_project_has_a_forum_category
    write_project(forum: true)
    @machine.with_repository(SLUG, "has_discussions" => true)

    run_cli

    assert_equal false, repo["has_discussions"]
    assert_match(/Changed: turned Discussions off/, @out.string)
  end

  # A stand-in for `gh` that never answers, run by the real runner with a short time limit.
  def hung_gh
    File.write(File.join(@home, "hang.rb"), "sleep 30")
    Shellwords.join([RbConfig.ruby, File.join(@home, "hang.rb")])
  end

  def test_a_gh_that_never_answers_stops_the_run_and_names_the_command_and_the_limit
    status = run_cli("--gh", hung_gh, machine: RepoSetup::CommandRunner.new(timeout: 0.5))

    assert_equal 1, status
    assert_includes @err.string, "api repos/setdef/widget failed: #{RbConfig.ruby} did not finish within 0.5 seconds, " \
                                 "so the script stopped it"
    assert_empty @out.string
  end

  def test_there_is_no_discussions_option
    assert_equal 2, run_cli("--discussions", "off")
  end

  def test_pull_requests_go_off_when_the_project_has_a_forum_category
    write_project(forum: true)
    @machine.with_repository(SLUG)

    run_cli

    assert_equal false, repo["has_pull_requests"]
    assert_includes @machine.commands, ["curl", "-sS", "--max-time", "30", "-o", "/dev/null", "-w", "%{http_code}", "#{FORUM}/c/widget/show.json"]
  end

  def test_without_a_forum_category_pull_requests_stay_as_they_are_and_the_report_says_so
    @machine.with_repository(SLUG, "has_pull_requests" => true)

    assert_equal 0, run_cli

    assert_equal true, repo["has_pull_requests"]
    assert_match(/pull requests.*left as they are.*no forum part/i, @out.string)
    assert_includes @out.string, "Add one when the project takes its patches on the forum."
    assert(@machine.commands.none? { |c| c.first == "curl" })
  end

  def test_pull_requests_already_off_stay_off_without_a_forum_category
    @machine.with_repository(SLUG, "has_pull_requests" => false)

    run_cli

    assert_equal false, repo["has_pull_requests"]
  end

  def test_a_declared_category_the_forum_lacks_is_reported_and_decides_nothing
    write_project(forum: true)
    @machine = FakeMachine.new

    assert_equal 0, run_cli

    assert_includes @out.string, "To do: The forum answered 404, not 200, for #{FORUM}/c/widget/show.json. " \
                                 "If the forum has no category widget yet, run the forum setup: " \
                                 "ruby #{ROOT}/forum/new_project_setup/new_project_setup.rb #{@project}"
    assert_equal false, repo["has_pull_requests"]
    assert_equal false, repo["has_discussions"]
  end

  def test_a_forum_that_does_not_answer_is_reported_and_does_not_fail_the_run
    write_project(forum: true)
    @machine.fail_with(["curl"], "curl: (6) Could not resolve host: forum.example.com")

    assert_equal 0, run_cli

    assert_match(/To do: .*widget.*Could not resolve host.*forum setup/m, @out.string)
    assert_includes @out.string, "To do: The forum category widget was not checked: " \
                                 "curl: (6) Could not resolve host: forum.example.com. If the forum has no category widget yet"
    assert_equal false, repo["has_pull_requests"]
  end

  def test_says_on_stderr_before_it_asks_the_forum_about_the_category
    write_project(forum: true)
    @machine.with_repository(SLUG)

    run_cli

    assert_includes @err.string, "About to ask the forum whether the category widget exists: " \
                                 "GET #{FORUM}/c/widget/show.json\n"
  end

  def test_a_dry_run_says_on_stderr_before_it_asks_the_forum_about_the_category
    write_project(forum: true)

    run_cli("--dry-run")

    assert_includes @err.string, "About to ask the forum whether the category widget exists: " \
                                 "GET #{FORUM}/c/widget/show.json\n"
    refute_includes @out.string, "About to ask the forum"
  end

  def test_a_forum_part_with_no_forum_url_in_the_config_skips_the_check_and_says_so
    write_project(forum: true)
    write_config("collaborators: {}\n")

    assert_equal 0, run_cli

    assert_match(/To do: .*forum_url/, @out.string)
    assert(@machine.commands.none? { |c| c.first == "curl" })
    assert_equal false, repo["has_pull_requests"]
  end

  def test_a_present_category_adds_no_to_do
    write_project(forum: true)

    run_cli

    refute_match(/forum setup/, @out.string)
  end

  def test_sets_the_default_branch_when_trunk_exists_and_is_not_the_default
    @machine.with_repository(SLUG)
    @machine.branch(SLUG, "main")
    @machine.branch(SLUG, "trunk")

    run_cli

    assert_equal "trunk", repo["default_branch"]
  end

  def test_from_1_0_0_on_stable_is_the_default_branch_when_it_exists
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v0.9.0", "v1.0.0")
    @machine.branch(SLUG, "trunk")
    @machine.branch(SLUG, "stable", at_tag: "v1.0.0")

    run_cli

    assert_equal "stable", repo["default_branch"]
    assert_includes @out.string, "Changed: made stable the default branch"
  end

  def test_a_tag_without_the_v_counts_too
    @machine.with_repository(SLUG).with_tags(SLUG, "2.0.0")
    @machine.branch(SLUG, "trunk")
    @machine.branch(SLUG, "stable", at_tag: "2.0.0")

    run_cli

    assert_equal "stable", repo["default_branch"]
  end

  def test_stable_that_is_already_the_default_is_reported_as_it_is
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0")
    @machine.branch(SLUG, "stable", at_tag: "v1.0.0")

    run_cli

    assert_includes @out.string, "Already: the default branch is stable"
    refute_includes @out.string, "Push trunk"
  end

  def test_a_prerelease_of_1_0_0_leaves_trunk_the_default_branch
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v0.9.0", "v1.0.0-beta.1")
    @machine.branch(SLUG, "trunk")

    run_cli

    assert_includes @out.string, "Already: the default branch is trunk"
  end

  def test_from_1_0_0_on_a_repository_without_a_stable_branch_gets_one_at_the_newest_release_and_it_becomes_the_default
    @machine.with_repository(SLUG, "default_branch" => "trunk")
            .with_tags(SLUG, "v0.9.0", "v1.0.0", "v1.10.0", "v1.9.0", "v2.0.0-rc.1")
    @machine.branch(SLUG, "trunk")

    run_cli

    assert_equal "commit-of-v1.10.0", repo["branch_shas"]["stable"]
    assert_equal "stable", repo["default_branch"]
    assert_includes @out.string, "Changed: created the stable branch at v1.10.0 (commit-"
    assert_includes @out.string, "Changed: made stable the default branch"
    assert_includes @machine.writes, ["gh", "api", "-X", "POST", "repos/#{SLUG}/git/refs",
                                      "-f", "ref=refs/heads/stable", "-f", "sha=commit-of-v1.10.0"]
  end

  def test_a_stable_branch_behind_the_newest_release_moves_forward_without_force
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0", "v1.1.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_tag_at(SLUG, "v1.1.0", "c3").with_parents(SLUG, "c2" => "c1", "c3" => "c2")
    @machine.branch(SLUG, "stable", at: "c1")

    run_cli

    assert_equal "c3", repo["branch_shas"]["stable"]
    assert_includes @out.string, "Changed: moved the stable branch forward to v1.1.0 (c3)"
    assert_includes @out.string, "Already: the default branch is stable"
    assert_includes @machine.writes, ["gh", "api", "-X", "PATCH", "repos/#{SLUG}/git/refs/heads/stable",
                                      "-f", "sha=c3", "-F", "force=false"]
  end

  def test_a_trunk_default_with_a_stable_branch_behind_is_moved_forward_and_then_made_the_default
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v1.0.0", "v1.1.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_tag_at(SLUG, "v1.1.0", "c2").with_parents(SLUG, "c2" => "c1")
    @machine.branch(SLUG, "trunk")
    @machine.branch(SLUG, "stable", at: "c1")

    run_cli

    assert_equal "c2", repo["branch_shas"]["stable"]
    assert_equal "stable", repo["default_branch"]
  end

  def test_the_stable_branch_is_compared_as_refs_heads_stable_even_when_a_tag_has_that_name
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0", "v1.1.0", "stable")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_tag_at(SLUG, "v1.1.0", "c2").with_parents(SLUG, "c2" => "c1")
    @machine.branch(SLUG, "stable", at: "c1")

    run_cli

    assert_includes @machine.commands.map { |c| c[2] }, "repos/#{SLUG}/compare/refs/heads/stable...c2"
    assert_equal "c2", repo["branch_shas"]["stable"]
  end

  def test_a_stable_branch_at_the_newest_release_is_left_alone_and_a_second_run_changes_nothing
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v1.0.0")
    @machine.branch(SLUG, "trunk")
    run_cli
    @machine.writes.clear
    @out.truncate(0)

    run_cli

    assert_includes @out.string, "Already: the stable branch is at v1.0.0"
    assert_includes @out.string, "Nothing to change."
    assert_empty(@machine.writes.select { |c| c.join(" ").include?("git/refs") })
  end

  def test_a_stable_branch_ahead_of_the_newest_release_is_left_alone
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_parents(SLUG, "c2" => "c1")
    @machine.branch(SLUG, "stable", at: "c2")

    run_cli

    assert_equal "c2", repo["branch_shas"]["stable"]
    assert_includes @out.string, "Already: the stable branch has the commit of v1.0.0"
    refute_includes @out.string, "To do: The stable branch"
  end

  def test_a_stable_branch_that_diverged_from_the_newest_release_is_left_alone_with_a_to_do
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_parents(SLUG, "c2" => "c0", "c1" => "c0")
    @machine.branch(SLUG, "stable", at: "c2")

    run_cli

    assert_equal "c2", repo["branch_shas"]["stable"]
    assert_includes @out.string, "To do: The stable branch and v1.0.0 each have commits the other lacks, so the stable " \
                                 "branch was not moved. Check by hand whether stable should be at v1.0.0"
    assert_includes @out.string, "Already: the default branch is stable"
    refute_includes @out.string, "The default branch was not changed"
    assert_equal "stable", repo["default_branch"]
    assert_empty(@machine.writes.select { |c| c.join(" ").include?("git/refs") })
  end

  def test_a_diverged_stable_branch_is_not_made_the_default_branch
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v1.0.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_parents(SLUG, "c2" => "c0", "c1" => "c0")
    @machine.branch(SLUG, "trunk")
    @machine.branch(SLUG, "stable", at: "c2")

    run_cli

    assert_equal "trunk", repo["default_branch"]
    assert_includes @out.string, "so the stable branch was not moved. The default branch was not changed (it is trunk now)."
    refute_includes @out.string, "made stable the default branch"
    refute_includes @out.string, "Push trunk"
    assert_empty(@machine.writes.select { |c| c.join(" ").include?("default_branch") })
  end

  def test_before_1_0_0_no_stable_branch_is_made
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v0.9.0")
    @machine.branch(SLUG, "trunk")

    run_cli

    refute_includes repo["branches"], "stable"
    assert_empty(@machine.writes.select { |c| c.join(" ").include?("git/refs") })
  end

  def test_a_dry_run_says_would_run_for_the_stable_branch_writes_and_sends_none
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v1.0.0")
    @machine.branch(SLUG, "trunk")

    run_cli("--dry-run")

    assert_includes @out.string, "Would run: gh api -X POST repos/setdef/widget/git/refs -f ref\\=refs/heads/stable -f sha\\=commit-of-v1.0.0"
    assert_includes @out.string, "Would change: created the stable branch at v1.0.0"
    assert_includes @out.string, "Would change: made stable the default branch"
    refute_includes repo["branches"], "stable"
  end

  def test_a_dry_run_says_would_run_for_moving_a_lagging_stable_branch
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0", "v1.1.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_tag_at(SLUG, "v1.1.0", "c2").with_parents(SLUG, "c2" => "c1")
    @machine.branch(SLUG, "stable", at: "c1")

    run_cli("--dry-run")

    assert_includes @out.string, "Would run: gh api -X PATCH repos/setdef/widget/git/refs/heads/stable -f sha\\=c2 -F force\\=false"
    assert_includes @out.string, "Would change: moved the stable branch forward to v1.1.0 (c2)"
    assert_equal "c1", repo["branch_shas"]["stable"]
  end

  def test_when_github_refuses_to_create_stable_the_failure_says_what_to_do_by_hand
    @machine.with_repository(SLUG, "default_branch" => "trunk").with_tags(SLUG, "v1.0.0")
    @machine.branch(SLUG, "trunk")
    @machine.fail_with(["gh", "api", "-X", "POST", "repos/setdef/widget/git/refs"], "gh: Resource not accessible (HTTP 403)")

    assert_equal 1, run_cli
    assert_includes @err.string, "Do this by hand: in a clone that has the tag, run " \
                                 "git push origin 'v1.0.0^{commit}:refs/heads/stable'"
  end

  def test_when_github_refuses_to_move_stable_the_failure_says_what_to_do_by_hand
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0", "v1.1.0")
            .with_tag_at(SLUG, "v1.0.0", "c1").with_tag_at(SLUG, "v1.1.0", "c2").with_parents(SLUG, "c2" => "c1")
    @machine.branch(SLUG, "stable", at: "c1")
    @machine.fail_with(["gh", "api", "-X", "PATCH", "repos/#{SLUG}/git/refs/heads/stable"], "gh: Validation Failed (HTTP 422)")

    assert_equal 1, run_cli
    assert_includes @err.string, "Do this by hand: in a clone that has the tag, run " \
                                 "git push origin 'v1.1.0^{commit}:refs/heads/stable'"
  end

  def test_from_1_0_0_on_the_local_folder_is_not_checked_for_its_branch
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "feature")
    @machine.with_repository(SLUG, "default_branch" => "stable").with_tags(SLUG, "v1.0.0")
    @machine.branch(SLUG, "stable", at_tag: "v1.0.0")

    run_cli

    refute_includes @out.string, "is on the branch"
    refute(@machine.commands.any? { |c| c.include?("--show-current") })
  end

  def test_before_1_0_0_the_local_folder_is_still_checked_for_trunk
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "feature")
    @machine.with_repository(SLUG).with_tags(SLUG, "v0.9.0")
    @machine.branch(SLUG, "trunk")

    run_cli

    assert_includes @out.string, "is on the branch feature, not trunk"
  end

  def test_a_refused_default_branch_change_prints_the_web_ui_step_and_exits_1
    write_project(forum: true)
    @machine.with_repository(SLUG, "has_wiki" => false, "has_projects" => false, "has_pull_requests" => false)
    @machine.branch(SLUG, "main")
    @machine.branch(SLUG, "trunk")
    @machine.fail_with(["gh", "api", "-X", "PATCH"], "HTTP 422")

    assert_equal 1, run_cli

    assert_includes @err.string, "Default branch"
  end

  def test_asks_for_a_push_when_trunk_does_not_exist_yet
    assert_equal 0, run_cli

    assert_equal "main", repo["default_branch"]
    assert_match(/push trunk.*run .* again/i, @out.string)
  end

  def test_a_remote_that_points_elsewhere_exits_1_and_is_left_alone
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/someone/else.git")

    assert_equal 1, run_cli

    assert_equal "https://github.com/someone/else.git", @machine.remotes[folder]
    assert_includes @err.string, "someone/else"
  end

  def test_an_origin_in_any_form_of_the_same_repository_is_right_and_left_alone
    ["https://github.com/setdef/widget", "https://github.com/setdef/widget.git", "git@github.com:setdef/widget",
     "ssh://git@github.com/setdef/widget.git", "git@github.com:SetDef/Widget.git"].each do |url|
      machine = FakeMachine.new.with_forum_category(FORUM, "widget")
      FileUtils.mkdir_p(File.join(folder, ".git"))
      machine.with_remote(folder, url)

      assert_equal 0, run_cli(machine: machine), url

      assert_equal url, machine.remotes[folder]
      refute(machine.writes.any? { |c| c.first == "git" }, url)
    end
  end

  def test_an_existing_clone_is_not_initialized_again
    FileUtils.mkdir_p(File.join(folder, ".git"))

    run_cli

    refute(@machine.commands.any? { |c| c[1] == "init" })
    assert_equal "git@github.com:setdef/widget.git", @machine.remotes[folder]
  end

  def test_an_existing_folder_on_another_branch_gets_a_to_do_with_the_rename_command_and_is_not_renamed
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "main")

    assert_equal 0, run_cli

    assert_includes @out.string, "To do: #{folder} is on the branch main, not trunk. " \
                                 "Rename it: git -C #{Shellwords.escape(folder)} branch -m main trunk"
    refute(@machine.writes.any? { |c| c.include?("branch") })
  end

  def test_an_existing_folder_on_another_branch_with_a_local_trunk_is_told_to_switch_to_it
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "stable")
    @machine.with_local_trunk(folder).with_remote_trunk(folder)

    run_cli

    assert_includes @out.string, "To do: #{folder} is on the branch stable, not trunk. " \
                                 "Switch to it: git -C #{Shellwords.escape(folder)} switch trunk"
    refute_includes @out.string, "branch -m"
  end

  def test_an_existing_folder_on_another_branch_with_only_origin_trunk_is_told_to_track_it
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "stable")
    @machine.with_remote_trunk(folder)

    run_cli

    assert_includes @out.string, "To do: #{folder} is on the branch stable, not trunk. " \
                                 "Switch to it: git -C #{Shellwords.escape(folder)} switch --track origin/trunk"
    refute_includes @out.string, "branch -m"
  end

  def test_an_existing_folder_on_trunk_gets_no_branch_to_do
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git")

    run_cli

    assert_includes @out.string, "Already: #{folder} is on the branch trunk"
    refute_includes @out.string, "branch -m"
  end

  def test_a_dry_run_prints_the_same_branch_to_do
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git").with_local_branch(folder, "master")

    run_cli("--dry-run")

    assert_includes @out.string, "branch -m master trunk"
  end

  def test_a_new_folder_is_initialized_on_trunk_without_asking_which_branch_it_is_on
    run_cli

    refute(@machine.commands.any? { |c| c.include?("--show-current") })
  end

  def test_a_folder_with_commits_and_no_origin_gets_origin_and_nothing_else_changes_locally
    FileUtils.mkdir_p(File.join(folder, ".git"))

    assert_equal 0, run_cli

    local_writes = @machine.writes.select { |c| c.first == "git" }
    assert_equal [["git", "-C", folder, "remote", "add", "origin", "git@github.com:setdef/widget.git"]], local_writes
  end

  def test_a_branch_that_cannot_be_read_is_reported_as_a_to_do
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git")
    @machine.fail_with(["git", "-C", folder, "branch"], "fatal: not a git repository")

    assert_equal 0, run_cli

    assert_includes @out.string, "To do: could not read the branch of #{folder}: fatal: not a git repository"
  end

  def test_dry_run_sends_no_write_and_prints_what_it_would_run
    assert_equal 0, run_cli("--dry-run")

    assert_empty @machine.repositories
    refute File.exist?(folder)
    assert_includes @out.string, "gh repo create setdef/widget --public"
    assert_includes @out.string, "git init -b trunk #{folder}"
    assert_includes @out.string, "COLLABORATORS_ONLY"
  end

  def test_the_script_sends_each_setting_as_a_gh_api_field
    assert_equal 0, run_cli

    assert_equal [
      %w[gh repo create setdef/widget --public],
      %w[gh api -X PATCH repos/setdef/widget -F has_wiki=false -F has_projects=false],
      ["gh", "api", "graphql", "-f", "query=#{RepoSetup::Github::UPDATE_REPOSITORY}", "-f", "input[repositoryId]=R_1",
       "-f", "input[issueCreationPolicy]=COLLABORATORS_ONLY", "-F", "input[hasDiscussionsEnabled]=true"],
      %w[gh api -X PUT repos/setdef/widget/private-vulnerability-reporting],
      %w[gh api -X PUT repos/setdef/widget/interaction-limits -f limit=collaborators_only -f expiry=six_months],
      %w[gh api -X PUT repos/setdef/widget/immutable-releases],
      %w[gh api -X PUT repos/setdef/widget/collaborators/widget-bot -f permission=maintain]
    ], @machine.writes.reject { |c| c.include?("repos/setdef/widget/rulesets") }.first(7)
  end

  def test_dry_run_on_an_existing_repository_prints_the_changes_only
    write_project(forum: true)
    settled_repository("has_wiki" => false, "has_projects" => false, "has_pull_requests" => false)
    @machine.repositories[SLUG].merge!("issue_creation_policy" => "COLLABORATORS_ONLY", "has_discussions" => false)
    @machine.with_collaborator(SLUG, "widget-bot", "maintain")
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git")

    assert_equal 0, run_cli("--dry-run")

    assert_includes @out.string, "Nothing to change."
    refute_includes @out.string, "Would run"
  end

  def test_another_gh_compatible_command_runs_instead_of_gh
    machine = FakeMachine.new(gh: ["my-gh"])

    assert_equal 0, run_cli("--gh", "my-gh", machine: machine)

    assert(machine.commands.any? { |c| c.first == "my-gh" })
    refute(machine.commands.any? { |c| c.first == "gh" })
  end

  def test_the_gh_option_may_carry_arguments
    machine = FakeMachine.new(gh: ["env", "GH_HOST=github.com"])

    run_cli("--gh", "env GH_HOST=github.com", machine: machine)

    assert_includes machine.commands.first, "GH_HOST=github.com"
  end

  def test_says_on_stderr_what_it_is_about_to_do_before_each_write
    run_cli

    assert_equal @machine.writes.size, @err.string.lines.grep(/\AAbout to /).size
  end

  def test_a_failing_command_exits_1_with_its_message
    @machine.fail_with(["gh", "repo", "create"], "HTTP 422: name already exists")

    assert_equal 1, run_cli

    assert_includes @err.string, "HTTP 422: name already exists"
  end

  def test_a_failing_issue_policy_update_prints_the_web_ui_step_and_exits_1
    @machine.fail_with(["gh", "api", "graphql"], "GraphQL: not available")

    assert_equal 1, run_cli

    assert_includes @err.string, "Settings"
    assert_includes @err.string, "Creation allowed by"
  end

  def test_the_by_hand_step_for_a_failed_graphql_update_says_how_to_set_discussions
    @machine.fail_with(["gh", "api", "graphql"], "GraphQL: not available")
    assert_equal 1, run_cli
    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Features, set Issues to " \
                                 "\"Creation allowed by: Collaborators only\", and turn Discussions on."

    write_project(forum: true)
    assert_equal 1, run_cli
    assert_includes @err.string, "and turn Discussions off."
  end

  def test_the_to_do_for_a_collaborator_no_file_lists_names_the_script_that_removes_no_one
    @machine.with_repository(SLUG).with_collaborator(SLUG, "carol", "write")

    run_cli

    assert_includes @out.string, "To do: carol has the role write, which github.yml doesn't list. Add carol to " \
                                 "github.yml, or remove them under Settings, Collaborators. new_repo_setup.rb removes no one."
  end

  EMPTY_REPOSITORY = "GitHub makes the first branch pushed to an empty repository its default branch " \
                     "(https://docs.github.com/en/pull-requests/reference/branches#about-the-default-branch), " \
                     "and the run checks that it is trunk."

  def test_the_push_to_do_for_a_new_repository_says_the_first_branch_pushed_becomes_the_default
    @machine.with_commit(folder)

    run_cli

    assert_includes @out.string, "To do: Push trunk (git push -u origin trunk), then run " \
                                 "ruby #{ROOT}/github/new_repo_setup/new_repo_setup.rb #{@project} again; " \
                                 "#{EMPTY_REPOSITORY}\n"
    refute_includes @out.string, "(it is main now)"
  end

  def test_the_push_to_do_for_a_repository_with_another_default_branch_names_it
    @machine.with_repository(SLUG).branch(SLUG, "main")
    @machine.with_commit(folder)

    run_cli

    assert_includes @out.string, "To do: Push trunk (git push -u origin trunk), then run " \
                                 "ruby #{ROOT}/github/new_repo_setup/new_repo_setup.rb #{@project} again; " \
                                 "the run checks that trunk is the default branch and sets it if not (it is main now)."
  end

  def test_every_run_again_line_repeats_the_options_given_with_each_path_made_absolute
    here = File.join(@home, "here")
    FileUtils.mkdir_p(here)
    File.write(File.join(here, "other site.yml"), CONFIG)
    machine = FakeMachine.new(gh: ["env", "GH_HOST=github.com"]).with_forum_category(FORUM, "widget")
    machine.with_repository(SLUG).with_ruleset(SLUG, TAG_RULESETS.first.merge("target" => "push"))

    assert_equal 0, run_cli("--config", "other site.yml", "--path", "w", "--gh", "env GH_HOST=github.com",
                            machine: machine, cwd: here)

    rerun = Shellwords.join(["ruby", "#{ROOT}/github/new_repo_setup/new_repo_setup.rb",
                             "--config", File.join(here, "other site.yml"), "--path", File.join(here, "w"),
                             "--gh", "env GH_HOST=github.com", @project])
    assert_includes @out.string, "then run #{rerun} again; GitHub makes"
    assert_includes @out.string, "under Rules, Rulesets, then run #{rerun} again."
  end

  def test_the_push_to_do_asks_for_the_first_commit_when_trunk_has_none
    run_cli

    path = Shellwords.escape(folder)
    assert_includes @out.string, "To do: Make the first commit, then push trunk, then run " \
                                 "ruby #{ROOT}/github/new_repo_setup/new_repo_setup.rb #{@project} again; " \
                                 "#{EMPTY_REPOSITORY} First check that " \
                                 "git -C #{path} status lists no file that mustn't be public. Then run: " \
                                 "git -C #{path} add -A, git -C #{path} commit -m \"chore: first commit\", " \
                                 "git -C #{path} push -u origin trunk"
  end

  def test_a_project_file_with_no_github_part_exits_2
    write_project(github: false, forum: true)

    assert_equal 2, run_cli
    assert_includes @err.string, "github"
    assert_empty @machine.commands
  end

  def test_a_project_file_without_visibility_exits_2
    File.write(@project, "github:\n  repository: #{SLUG}\n")

    assert_equal 2, run_cli
    assert_includes @err.string, "visibility"
  end

  def test_a_missing_project_file_exits_2
    assert_equal 2, run_cli(project: File.join(@home, "none.yml"))
  end

  def test_bad_usage_exits_2
    assert_equal 2, run_cli(project: nil)
    assert_equal 2, run_cli("--bogus")
    assert_equal 2, run_cli("--public")
    assert_equal 2, run_cli("--forum-category", "widget")
    assert_equal 2, run_cli("--discussions", "off")
    assert_equal 2, run_cli(project: [@project, @project])
  end

  def test_the_listed_role_is_set_on_a_new_repository_whose_creator_is_its_admin
    assert_equal 0, run_cli

    assert_equal "admin", repo["collaborators"]["a-person"]
    assert_equal "maintain", repo["collaborators"]["widget-bot"]
    assert_match(/Changed: set widget-bot to maintain \(was none\)/, @out.string)
  end

  def test_a_private_repositorys_non_collaborator_has_the_role_none
    settled_repository.with_collaborator(SLUG, "widget-bot", "")

    assert_equal 0, run_cli

    assert_includes @out.string, "Changed: set widget-bot to maintain (was none)"
  end

  def test_a_role_that_already_matches_is_not_sent_and_the_report_says_so
    settled_repository
            .with_collaborator(SLUG, "widget-bot", "maintain")

    run_cli

    assert(@machine.writes.none? { |c| c.include?("PUT") })
    assert_includes @out.string, "Already: widget-bot is maintain"
  end

  def test_only_the_roles_that_differ_are_sent
    write_config("collaborators:\n  widget-bot: maintain\n  other-bot: triage\n")
    settled_repository
            .with_collaborator(SLUG, "widget-bot", "maintain")

    run_cli

    puts = @machine.writes.select { |c| c.include?("PUT") }
    assert_equal 1, puts.size
    assert_includes puts.first.join(" "), "other-bot"
    assert_equal "triage", repo["collaborators"]["other-bot"]
  end

  def test_a_higher_role_is_lowered_to_the_listed_one
    @machine.with_repository(SLUG).with_collaborator(SLUG, "widget-bot", "admin")

    run_cli

    assert_equal "maintain", repo["collaborators"]["widget-bot"]
    assert_match(/set widget-bot to maintain \(was admin\)/, @out.string)
  end

  def test_pull_and_push_are_compared_with_the_names_github_reports
    write_config("collaborators:\n  reader: pull\n  writer: push\n")
    settled_repository.with_collaborator(SLUG, "reader", "read").with_collaborator(SLUG, "writer", "write")

    run_cli

    assert(@machine.writes.none? { |c| c.include?("PUT") })
  end

  def test_someone_outside_the_organization_is_invited_and_the_report_says_so
    @machine.with_outsider("widget-bot")

    run_cli

    assert_match(/invited widget-bot as maintain.*accept/i, @out.string)
  end

  def test_a_pending_invitation_with_the_right_role_is_not_sent_again_and_is_reported
    @machine.with_outsider("widget-bot")
    run_cli
    @machine.writes.clear
    @out.truncate(0)
    @out.rewind

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.include?("PUT") })
    assert_match(/To do: widget-bot hasn't accepted the invitation/, @out.string)
  end

  def test_a_pending_invitation_with_another_role_is_sent_again
    @machine.with_repository(SLUG)
    @machine.repositories[SLUG]["invitations"]["widget-bot"] = "triage"
    @machine.with_outsider("widget-bot")

    run_cli

    assert(@machine.writes.any? { |c| c.include?("PUT") })
  end

  def test_an_invitation_list_the_account_may_not_read_counts_as_no_invitations
    @machine.fail_with(["gh", "api", "repos/setdef/widget/invitations?per_page=100"], "HTTP 403")

    assert_equal 0, run_cli
    assert_equal "maintain", repo["collaborators"]["widget-bot"]
  end

  def test_a_collaborator_the_config_does_not_list_is_reported_and_kept
    @machine.with_repository(SLUG).with_collaborator(SLUG, "carol", "write")

    assert_equal 0, run_cli

    assert_match(/To do: .*carol.*write/, @out.string)
    assert_equal "write", repo["collaborators"]["carol"]
    assert(@machine.commands.none? { |c| c.include?("DELETE") })
  end

  def test_the_account_running_the_script_is_not_reported_as_unlisted
    run_cli

    refute_match(/To do: .*a-person/, @out.string)
  end

  def test_a_listed_account_below_admin_cannot_run_the_script_and_exits_2
    machine = FakeMachine.new(user: "Widget-Bot")

    assert_equal 2, run_cli(machine: machine)

    assert_empty machine.repositories
    assert_empty machine.writes
    assert_includes @err.string, "Widget-Bot"
    assert_includes @err.string, "maintain"
    assert_match(/person's account/, @err.string)
  end

  def test_a_listed_account_with_admin_may_run_the_script
    write_config("collaborators:\n  a-person: admin\n")

    assert_equal 0, run_cli
  end

  def test_a_dry_run_goes_ahead_with_any_account_and_says_the_real_run_would_stop
    machine = FakeMachine.new(user: "widget-bot").with_forum_category(FORUM, "widget")

    assert_equal 0, run_cli("--dry-run", machine: machine)

    assert_includes @out.string, "To do: gh is signed in as widget-bot, which github.yml lists as maintain. GitHub " \
                                 "makes whoever creates a repository its admin, so sign in with a person's account " \
                                 "(gh auth login) to run this. Without --dry-run, the script stops here, before it " \
                                 "creates anything, and exits with 2."
    assert_empty machine.repositories
  end

  def test_an_account_listed_below_admin_may_run_the_script_on_a_repository_that_exists
    machine = FakeMachine.new(user: "widget-bot").with_forum_category(FORUM, "widget")
    machine.with_repository(SLUG)

    assert_equal 0, run_cli(machine: machine)

    assert_equal false, machine.repositories.fetch(SLUG)["has_wiki"]
    refute_includes @out.string, "gh is signed in as"
  end

  def test_dry_run_prints_the_role_change_and_sends_none
    @machine.with_repository(SLUG)

    run_cli("--dry-run")

    assert_match(/Would change: set widget-bot to maintain/, @out.string)
    assert_empty @machine.repositories.fetch(SLUG)["collaborators"]
  end

  def test_roles_are_set_after_the_settings_and_before_the_local_folder
    write_project(forum: true)
    run_cli

    writes = @machine.writes.map { |c| c.join(" ") }
    patch = writes.index { |w| w.include?("PATCH") }
    put = writes.index { |w| w.include?("PUT") }
    init = writes.index { |w| w.include?("git init") || w.start_with?("git init") }
    assert patch < put
    assert put < init
  end

  def test_a_refused_role_change_prints_the_web_ui_step_and_exits_1
    @machine.fail_with(["gh", "api", "-X", "PUT", "repos/setdef/widget/collaborators/widget-bot"], "HTTP 403")

    assert_equal 1, run_cli

    assert_includes @err.string, "Collaborators"
    assert_includes @err.string, "widget-bot"
  end

  # A repository that a-person, the account gh is signed in as, owns itself.
  PERSONAL = "a-person/widget"

  def personal_repository(collaborators)
    write_project(repository: PERSONAL)
    write_config("collaborators:\n#{collaborators.map { |login, role| "  #{login}: #{role}\n" }.join}",
                 folders: "local_root: #{File.join(@home, 'code')}\n")
    @machine.with_personal_account("a-person").with_repository(PERSONAL, **SETTLED).with_interaction_limit(PERSONAL)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(PERSONAL, ruleset) }
    @machine.repositories[PERSONAL]["collaborators"]["a-person"] = "admin"
    @machine.repositories[PERSONAL]
  end

  def test_on_a_personal_repository_a_push_collaborator_is_added_with_no_permission_field
    personal_repository("widget-bot" => "push")

    assert_equal 0, run_cli

    assert_includes @machine.writes, ["gh", "api", "-X", "PUT", "repos/#{PERSONAL}/collaborators/widget-bot"]
    assert_includes @out.string, "Changed: set widget-bot to push (was none)"
  end

  def test_on_a_personal_repository_a_collaborator_github_reports_as_write_matches_push
    personal_repository("widget-bot" => "push")["collaborators"]["widget-bot"] = "write"

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("collaborators") })
    assert_includes @out.string, "Already: widget-bot is push"
    refute_includes @out.string, "doesn't list"
  end

  def test_on_a_personal_repository_another_role_is_a_to_do_and_nothing_is_sent
    personal_repository("widget-bot" => "maintain")

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("collaborators") })
    assert_includes @out.string, "To do: The site file lists widget-bot as maintain, but a-person is a personal " \
                                 "account, and GitHub gives every collaborator on a personal account's repository " \
                                 "the role push, which it reports as write. So new_repo_setup.rb sets no role for " \
                                 "widget-bot. List widget-bot as push in the site file, or transfer the repository " \
                                 "to an organization."
  end

  def test_on_a_personal_repository_the_owner_is_admin_and_any_other_role_for_them_is_a_to_do
    personal_repository("a-person" => "admin")
    assert_equal 0, run_cli
    assert_includes @out.string, "Already: a-person is admin"

    personal_repository("a-person" => "push")
    assert_equal 0, run_cli
    assert_includes @out.string, "To do: The site file lists a-person as push, but a-person owns #{PERSONAL}, and " \
                                 "GitHub gives the owner of a personal account's repository the role admin. So " \
                                 "new_repo_setup.rb sets no role for a-person. List a-person as admin in the site " \
                                 "file, or leave them out."
    assert(@machine.writes.none? { |c| c.join(" ").include?("collaborators") })
  end

  def test_on_a_personal_repository_the_owner_is_not_reported_as_unlisted_to_another_account
    personal_repository("widget-bot" => "push")["collaborators"]["widget-bot"] = "write"
    @machine.user = "someone-else"

    assert_equal 0, run_cli

    refute_includes @out.string, "a-person has the role admin"
  end

  def test_a_dry_run_for_a_personal_repository_that_does_not_exist_asks_github_what_the_owner_is
    write_project(repository: PERSONAL)
    write_config("collaborators:\n  widget-bot: push\n", folders: "local_root: #{File.join(@home, 'code')}\n")
    @machine.with_personal_account("a-person")

    assert_equal 0, run_cli("--dry-run")

    assert_includes @out.string, "Would run: gh api -X PUT repos/#{PERSONAL}/collaborators/widget-bot\n"
  end

  def test_on_a_personal_repository_the_owner_is_known_whatever_the_letter_case_of_the_site_file
    personal_repository("A-Person" => "push")

    assert_equal 0, run_cli

    assert_includes @out.string, "To do: The site file lists A-Person as push, but A-Person owns #{PERSONAL}"
    assert(@machine.writes.none? { |c| c.join(" ").include?("collaborators") })
  end

  def test_a_dry_run_for_a_personal_repository_that_does_not_exist_leaves_its_owner_as_admin
    write_project(repository: PERSONAL)
    write_config("collaborators:\n  a-person: admin\n", folders: "local_root: #{File.join(@home, 'code')}\n")
    @machine.with_personal_account("a-person")

    assert_equal 0, run_cli("--dry-run")

    assert_includes @out.string, "Already: a-person is admin"
    refute_includes @out.string, "collaborators/a-person"
  end

  PVR_READ = ["gh", "api", "repos/setdef/widget/private-vulnerability-reporting"].freeze
  PVR_ENABLE = ["gh", "api", "-X", "PUT", "repos/setdef/widget/private-vulnerability-reporting"].freeze

  def test_a_public_repository_gets_private_vulnerability_reporting_and_the_report_says_so
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli

    assert_equal true, repo["private_vulnerability_reporting"]
    assert_includes @machine.writes, PVR_ENABLE
    assert_includes @out.string, "Changed: turned private vulnerability reporting on"
  end

  def test_a_public_repository_that_has_it_on_is_left_alone_and_the_report_says_so
    @machine.with_repository(SLUG, "private_vulnerability_reporting" => true)

    assert_equal 0, run_cli

    refute_includes @machine.writes, PVR_ENABLE
    assert_includes @out.string, "Already: private vulnerability reporting is on"
  end

  def test_a_new_public_repository_gets_it_too
    assert_equal 0, run_cli

    assert_equal true, repo["private_vulnerability_reporting"]
  end

  def test_a_private_repository_is_not_asked_and_the_report_says_nothing
    @machine.with_repository(SLUG, "private" => true)
    write_project(visibility: "private")

    assert_equal 0, run_cli

    refute_includes @machine.commands, PVR_READ
    assert_equal false, repo["private_vulnerability_reporting"]
    refute_match(/vulnerability/, @out.string)
  end

  def test_a_dry_run_prints_the_call_and_turns_nothing_on
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli("--dry-run")

    assert_equal false, repo["private_vulnerability_reporting"]
    assert_includes @out.string, "Would run: gh api -X PUT repos/setdef/widget/private-vulnerability-reporting"
    assert_includes @out.string, "Would change: turned private vulnerability reporting on"
  end

  def test_a_state_the_account_may_not_read_is_reported_and_nothing_is_sent
    @machine.with_repository(SLUG)
    @machine.fail_with(PVR_READ, "gh: Forbidden (HTTP 403)")

    assert_equal 0, run_cli

    refute_includes @machine.writes, PVR_ENABLE
    assert_includes @out.string, "To do: Private vulnerability reporting was not checked, because GitHub did not let " \
                                 "this account read it."
  end

  def test_a_refused_enabling_prints_the_web_ui_step_and_exits_1
    @machine.with_repository(SLUG)
    @machine.fail_with(PVR_ENABLE, "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_cli

    assert_includes @err.string, "Advanced Security"
    assert_includes @err.string, "Private vulnerability reporting"
  end

  IMMUTABLE_READ = ["gh", "api", "repos/setdef/widget/immutable-releases"].freeze
  IMMUTABLE_ENABLE = ["gh", "api", "-X", "PUT", "repos/setdef/widget/immutable-releases"].freeze

  def test_immutable_releases_are_turned_on_and_the_report_says_so
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli

    assert_equal true, repo["immutable_releases"]
    assert_includes @out.string, "Changed: turned immutable releases on"
  end

  def test_immutable_releases_that_are_on_are_left_alone_and_the_report_says_so
    @machine.with_repository(SLUG, "immutable_releases" => true)

    assert_equal 0, run_cli

    refute_includes @machine.writes, IMMUTABLE_ENABLE
    assert_includes @out.string, "Already: immutable releases are on"
  end

  def test_a_new_repository_and_a_private_one_get_immutable_releases_too
    write_project(visibility: "private")

    assert_equal 0, run_cli

    assert_equal true, repo["immutable_releases"]
  end

  def test_a_dry_run_prints_the_immutable_releases_call_and_turns_nothing_on
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli("--dry-run")

    assert_equal false, repo["immutable_releases"]
    assert_includes @out.string, "Would run: gh api -X PUT repos/setdef/widget/immutable-releases"
    assert_includes @out.string, "Would change: turned immutable releases on"
  end

  # GitHub answers 404 to an account that isn't an admin, whether the setting
  # is on or off, so only an admin's 404 means off.
  def test_an_account_that_is_not_an_admin_is_told_it_was_not_checked_and_nothing_is_sent
    @machine.with_repository(SLUG, "immutable_releases" => true, "permissions" => { "admin" => false })

    assert_equal 0, run_cli

    refute_includes @machine.writes, IMMUTABLE_ENABLE
    assert_includes @out.string, "To do: Immutable releases were not checked, because only an admin of the " \
                                 "repository can read the setting."
  end

  def test_a_forbidden_answer_is_read_as_not_checked
    @machine.with_repository(SLUG)
    @machine.fail_with(IMMUTABLE_READ, "gh: Forbidden (HTTP 403)")

    assert_equal 0, run_cli

    refute_includes @machine.writes, IMMUTABLE_ENABLE
    assert_includes @out.string, "To do: Immutable releases were not checked"
  end

  def test_a_refused_immutable_releases_call_prints_the_web_ui_step_and_exits_1
    @machine.with_repository(SLUG)
    @machine.fail_with(IMMUTABLE_ENABLE, "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_cli

    assert_includes @err.string, "Enable release immutability"
  end

  RULESETS_LIST = ["gh", "api", "repos/setdef/widget/rulesets?includes_parents=false&per_page=100"].freeze
  RULESET_CREATE = ["gh", "api", "-X", "POST", "repos/setdef/widget/rulesets"].freeze

  # What a ruleset holds, without the parts GitHub adds.
  def shape(ruleset) = ruleset.slice("name", "target", "enforcement", "conditions", "rules", "bypass_actors")
  def rulesets_on_github = repo["rulesets"].map { |ruleset| shape(ruleset) }
  def wanted_rulesets = TAG_RULESETS.map { |ruleset| shape(ruleset) }

  def test_a_repository_without_the_tag_rulesets_gets_both
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli

    assert_equal wanted_rulesets, rulesets_on_github
    assert_includes @out.string, "Changed: created the ruleset \"Release tags\": no one may update or delete a version tag"
    assert_includes @out.string, "Changed: created the ruleset \"Release 1.0.0\": only the repository admin " \
                                 "role may create, update, or delete v1.0.0"
  end

  def test_a_new_repository_gets_the_tag_rulesets
    assert_equal 0, run_cli

    assert_equal wanted_rulesets, rulesets_on_github
  end

  def test_each_ruleset_is_sent_as_gh_api_fields
    @machine.with_repository(SLUG)

    run_cli

    assert_includes @machine.writes, [
      *RULESET_CREATE, "-f", "name=Release 1.0.0", "-f", "target=tag", "-f", "enforcement=active",
      "-f", "conditions[ref_name][include][]=refs/tags/**/v1.0.0", "-f", "conditions[ref_name][exclude][]",
      "-f", "rules[][type]=creation", "-f", "rules[][type]=update", "-f", "rules[][type]=deletion",
      "-F", "bypass_actors[][actor_id]=5", "-f", "bypass_actors[][actor_type]=RepositoryRole",
      "-f", "bypass_actors[][bypass_mode]=always"
    ]
    assert_includes @machine.writes.find { |c| c.include?("name=Release tags") }, "bypass_actors[]"
  end

  def test_tag_rulesets_that_are_right_are_left_alone_and_the_report_says_so
    settled_repository

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("rulesets") })
    assert_includes @out.string, "Already: the ruleset \"Release tags\" is in place: no one may update or delete a version tag"
    assert_includes @out.string, "Already: the ruleset \"Release 1.0.0\" is in place: only the repository " \
                                 "admin role may create, update, or delete v1.0.0"
  end

  def test_a_ruleset_of_the_same_name_that_differs_is_updated_in_place
    @machine.with_repository(SLUG)
    @machine.with_ruleset(SLUG, TAG_RULESETS.first.merge("enforcement" => "disabled", "rules" => [{ "type" => "deletion" }]))
    id = repo["rulesets"].first["id"]

    assert_equal 0, run_cli

    assert_includes @machine.writes.map { |c| c.first(5) }, ["gh", "api", "-X", "PUT", "repos/setdef/widget/rulesets/#{id}"]
    assert_equal wanted_rulesets, rulesets_on_github
    assert_includes @out.string, "Changed: updated the ruleset \"Release tags\": no one may update or delete a version tag"
  end

  def test_rulesets_that_match_only_unprefixed_tags_are_updated_to_match_prefixed_tags_too
    @machine.with_repository(SLUG)
    [["refs/tags/v*"], ["refs/tags/v1.0.0"]].zip(TAG_RULESETS).each do |old, ruleset|
      @machine.with_ruleset(SLUG, ruleset.merge("conditions" => { "ref_name" => { "include" => old, "exclude" => [] } }))
    end

    assert_equal 0, run_cli

    assert_equal wanted_rulesets, rulesets_on_github
    assert_includes @out.string, "Changed: updated the ruleset \"Release tags\""
    assert_includes @out.string, "Changed: updated the ruleset \"Release 1.0.0\""
  end

  def test_a_release_tags_ruleset_that_matches_every_v_tag_is_updated_to_match_version_tags_only
    @machine.with_repository(SLUG)
    old = { "ref_name" => { "include" => ["refs/tags/**/v*"], "exclude" => [] } }
    @machine.with_ruleset(SLUG, TAG_RULESETS.first.merge("conditions" => old)).with_ruleset(SLUG, TAG_RULESETS.last)

    assert_equal 0, run_cli

    assert_equal wanted_rulesets, rulesets_on_github
    assert_includes @out.string, "Changed: updated the ruleset \"Release tags\""
    refute_includes @out.string, "Release 1.0.0\": only"
  end

  def test_each_difference_in_a_ruleset_is_updated
    [{ "enforcement" => "evaluate" }, { "conditions" => { "ref_name" => { "include" => ["refs/tags/*"], "exclude" => [] } } },
     { "conditions" => { "ref_name" => { "include" => ["refs/tags/v1.0.0"], "exclude" => ["refs/tags/v9"] } } },
     { "bypass_actors" => [] }, { "rules" => [{ "type" => "creation" }, { "type" => "update" }] }].each do |change|
      @machine = FakeMachine.new.with_repository(SLUG)
      @machine.with_ruleset(SLUG, TAG_RULESETS.first).with_ruleset(SLUG, TAG_RULESETS.last.merge(change))

      run_cli

      assert_equal wanted_rulesets, rulesets_on_github, change.inspect
    end
  end

  def test_a_second_run_changes_nothing
    @machine.with_repository(SLUG)
    run_cli
    writes = @machine.writes.size
    @out.truncate(0)

    assert_equal 0, run_cli

    assert_equal writes, @machine.writes.size
    assert_includes @out.string, "Nothing to change."
  end

  def test_another_tag_ruleset_is_left_alone_and_reported
    settled_repository.with_ruleset(SLUG, "name" => "Keep tags", "target" => "tag", "enforcement" => "active",
                                          "conditions" => { "ref_name" => { "include" => ["~ALL"], "exclude" => [] } },
                                          "rules" => [{ "type" => "creation" }], "bypass_actors" => [])
    other = repo["rulesets"].last

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("rulesets") })
    assert_equal "Keep tags", other["name"]
    assert_includes @out.string, "To do: The tag ruleset \"Keep tags\" isn't one new_repo_setup.rb makes, so it " \
                                 "was left as it is. GitHub applies its rules to tags too: check that Cutter's " \
                                 "release workflow may still create version tags under it."
  end

  def test_a_branch_ruleset_is_left_alone_and_not_reported
    settled_repository.with_ruleset(SLUG, "name" => "Protect trunk", "target" => "branch", "enforcement" => "active")

    assert_equal 0, run_cli

    refute_includes @out.string, "Protect trunk"
  end

  def test_a_ruleset_of_the_same_name_with_another_target_is_left_alone_and_reported
    @machine.with_repository(SLUG).with_ruleset(SLUG, TAG_RULESETS.first)
    @machine.with_ruleset(SLUG, TAG_RULESETS.last.merge("target" => "push"))

    assert_equal 0, run_cli

    assert_equal "push", repo["rulesets"].last["target"]
    assert_equal 2, repo["rulesets"].size
    assert_includes @out.string, "To do: The ruleset \"Release 1.0.0\" targets push, not tags, so it was left as " \
                                 "it is. Rename it in the repository's Settings, under Rules, Rulesets, then run"
  end

  def test_a_bypass_list_the_account_may_not_read_is_reported_and_nothing_is_sent
    settled_repository("permissions" => { "admin" => false })

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("rulesets") })
    assert_includes @out.string, "To do: Who may bypass the ruleset \"Release 1.0.0\" was not checked, because " \
                                 "only an admin of the repository can read it."
    refute_includes @out.string, "Who may bypass the ruleset \"Release tags\""
  end

  def test_rulesets_the_account_cannot_list_are_reported_and_nothing_is_sent
    @machine.with_repository(SLUG)
    @machine.fail_with(RULESETS_LIST, "gh: Not Found (HTTP 404)")

    assert_equal 0, run_cli

    assert(@machine.writes.none? { |c| c.join(" ").include?("rulesets") })
    assert_includes @out.string, "To do: The tag rulesets were not checked, because GitHub did not let this " \
                                 "account list the repository's rulesets."
  end

  def test_a_dry_run_prints_the_ruleset_calls_and_creates_nothing
    @machine.with_repository(SLUG)

    assert_equal 0, run_cli("--dry-run")

    assert_empty repo["rulesets"]
    assert_includes @out.string, "Would run: gh api -X POST repos/setdef/widget/rulesets -f name\\=Release\\ tags"
    assert_includes @out.string, "Would change: created the ruleset \"Release 1.0.0\""
  end

  def test_a_refused_ruleset_call_prints_the_web_ui_step_and_exits_1
    @machine.with_repository(SLUG)
    @machine.fail_with(RULESET_CREATE, "gh: Forbidden (HTTP 403)")

    assert_equal 1, run_cli

    assert_includes @err.string, "Do this by hand: In the repository's Settings, under Rules, Rulesets"
  end

  def test_the_config_option_replaces_the_default_file
    other = File.join(@home, "other.yml")
    File.write(other, "collaborators:\n  other-bot: triage\n")

    run_cli("--config", other, "--path", File.join(@home, "w"))

    assert_equal "triage", repo["collaborators"]["other-bot"]
    refute repo["collaborators"].key?("widget-bot")
  end

  def test_a_relative_config_is_taken_from_the_current_folder
    here = File.join(@home, "here")
    FileUtils.mkdir_p(here)
    File.write(File.join(here, "other.yml"), "collaborators:\n  other-bot: triage\n")

    run_cli("--config", "other.yml", "--path", File.join(@home, "w"), cwd: here)

    assert_equal "triage", repo["collaborators"]["other-bot"]
  end

  def test_a_config_that_starts_with_a_tilde_is_taken_from_the_home_folder
    File.write(File.join(@home, "other.yml"), "collaborators:\n  other-bot: triage\n")

    run_cli("--config", "~/other.yml", "--path", File.join(@home, "w"), cwd: File.join(@home, "here"))

    assert_equal "triage", repo["collaborators"]["other-bot"]
  end

  def test_a_relative_path_is_taken_from_the_current_folder
    here = File.join(@home, "here")
    FileUtils.mkdir_p(here)

    assert_equal 0, run_cli("--path", "w", cwd: here)

    assert File.directory?(File.join(here, "w", ".git"))
  end

  def test_a_path_that_starts_with_a_tilde_is_taken_from_the_home_folder
    assert_equal 0, run_cli("--path", "~/w", cwd: File.join(@home, "here"))

    assert File.directory?(File.join(@home, "w", ".git"))
  end

  def test_a_missing_config_exits_2_before_any_call
    FileUtils.rm(@config)

    assert_equal 2, run_cli

    assert_includes @err.string, "github.example.yml"
    assert_empty @machine.commands
  end

  def test_help_prints_the_man_page_and_exits_0
    assert_equal 0, run_cli("--help")
    assert_equal "HELP TEXT\n", @out.string
  end
end
