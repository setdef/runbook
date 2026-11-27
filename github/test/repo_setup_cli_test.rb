# frozen_string_literal: true

require_relative "test_helper"

class RepoSetupCliTest < Minitest::Test
  SLUG = "setdef/widget"

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def run_cli(*argv, machine: @machine)
    RepoSetup::Cli.new(argv, help: "HELP TEXT\n", home: @home, out: @out, err: @err, runner: machine).run
  end

  def repo = @machine.repositories.fetch(SLUG)
  def folder = File.join(@home, "Developer", "setdef", "widget")

  def test_creates_a_missing_public_repository_and_applies_every_setting
    assert_equal 0, run_cli(SLUG, "--public", "--description", "A widget")

    assert_equal false, repo["private"]
    assert_equal "A widget", repo["description"]
    assert_equal false, repo["has_wiki"]
    assert_equal false, repo["has_projects"]
    assert_equal false, repo["has_pull_requests"]
    assert_equal "COLLABORATORS_ONLY", repo["issue_creation_policy"]
  end

  def test_creates_a_private_repository
    assert_equal 0, run_cli(SLUG, "--private")

    assert_equal true, repo["private"]
  end

  def test_visibility_is_required_to_create
    assert_equal 2, run_cli(SLUG)
    assert_includes @err.string, "--public or --private"
    assert_empty @machine.writes
  end

  def test_makes_the_folder_runs_git_init_and_sets_origin
    run_cli(SLUG, "--public")

    assert File.directory?(File.join(folder, ".git"))
    assert_includes @machine.commands, ["git", "init", "-b", "trunk", folder]
    assert_equal "https://github.com/setdef/widget.git", @machine.remotes[folder]
  end

  def test_a_path_option_replaces_the_default_folder
    other = File.join(@home, "elsewhere", "w")

    run_cli(SLUG, "--public", "--path", other)

    assert File.directory?(File.join(other, ".git"))
    refute File.exist?(folder)
  end

  def test_running_twice_changes_nothing_the_second_time_and_says_so
    run_cli(SLUG, "--public")
    snapshot = Marshal.load(Marshal.dump([@machine.repositories, @machine.remotes]))
    @machine.writes.clear
    @out.truncate(0)
    @out.rewind

    assert_equal 0, run_cli(SLUG, "--public")

    assert_empty @machine.writes
    assert_equal snapshot, [@machine.repositories, @machine.remotes]
    assert_includes @out.string, "Nothing to change."
  end

  def test_the_first_run_does_not_say_nothing_to_change
    run_cli(SLUG, "--public")

    refute_includes @out.string, "Nothing to change."
    assert_includes @out.string, "created"
  end

  def test_an_existing_repository_is_not_created_and_only_differing_settings_are_sent
    @machine.with_repository(SLUG, "has_wiki" => false, "has_projects" => false)

    assert_equal 0, run_cli(SLUG)

    refute(@machine.commands.any? { |c| c[1, 2] == %w[repo create] })
    patches = @machine.commands.select { |c| c.include?("PATCH") }
    assert_equal 1, patches.size
    assert_equal false, repo["has_pull_requests"]
  end

  def test_an_existing_repository_keeps_its_visibility_and_the_report_says_so
    @machine.with_repository(SLUG, "private" => true)

    assert_equal 0, run_cli(SLUG, "--public")

    assert_equal true, repo["private"]
    assert_match(/visibility.*private.*not changed/i, @out.string)
  end

  def test_description_is_applied_to_an_existing_repository_only_when_given
    @machine.with_repository(SLUG, "description" => "Old")

    run_cli(SLUG)
    assert_equal "Old", repo["description"]

    run_cli(SLUG, "--description", "New")
    assert_equal "New", repo["description"]
  end

  def test_discussions_are_left_alone_unless_asked
    @machine.with_repository(SLUG, "has_discussions" => true)

    run_cli(SLUG)
    assert_equal true, repo["has_discussions"]

    run_cli(SLUG, "--discussions", "off")
    assert_equal false, repo["has_discussions"]
  end

  def test_sets_the_default_branch_when_trunk_exists_and_is_not_the_default
    @machine.with_repository(SLUG)
    @machine.branch(SLUG, "main")
    @machine.branch(SLUG, "trunk")

    run_cli(SLUG)

    assert_equal "trunk", repo["default_branch"]
  end

  def test_a_refused_default_branch_change_prints_the_web_ui_step_and_exits_1
    @machine.with_repository(SLUG, "has_wiki" => false, "has_projects" => false, "has_pull_requests" => false)
    @machine.branch(SLUG, "main")
    @machine.branch(SLUG, "trunk")
    @machine.fail_with(["gh", "api", "-X", "PATCH"], "HTTP 422")

    assert_equal 1, run_cli(SLUG)

    assert_includes @err.string, "Default branch"
  end

  def test_asks_for_a_push_when_trunk_does_not_exist_yet
    assert_equal 0, run_cli(SLUG, "--public")

    assert_equal "main", repo["default_branch"]
    assert_match(/push trunk.*run .* again/i, @out.string)
  end

  def test_a_remote_that_points_elsewhere_exits_1_and_is_left_alone
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/someone/else.git")

    assert_equal 1, run_cli(SLUG, "--public")

    assert_equal "https://github.com/someone/else.git", @machine.remotes[folder]
    assert_includes @err.string, "someone/else"
  end

  def test_an_existing_clone_is_not_initialized_again
    FileUtils.mkdir_p(File.join(folder, ".git"))

    run_cli(SLUG, "--public")

    refute(@machine.commands.any? { |c| c[1] == "init" })
    assert_equal "https://github.com/setdef/widget.git", @machine.remotes[folder]
  end

  def test_dry_run_sends_no_write_and_prints_what_it_would_run
    assert_equal 0, run_cli("--dry-run", SLUG, "--public")

    assert_empty @machine.repositories
    refute File.exist?(folder)
    assert_includes @out.string, "gh repo create setdef/widget --public"
    assert_includes @out.string, "git init -b trunk #{folder}"
    assert_includes @out.string, "COLLABORATORS_ONLY"
  end

  def test_dry_run_on_an_existing_repository_prints_the_changes_only
    @machine.with_repository(SLUG, "has_wiki" => false, "has_projects" => false, "has_pull_requests" => false)
    @machine.repositories[SLUG]["issue_creation_policy"] = "COLLABORATORS_ONLY"
    FileUtils.mkdir_p(File.join(folder, ".git"))
    @machine.with_remote(folder, "https://github.com/setdef/widget.git")

    assert_equal 0, run_cli("--dry-run", SLUG)

    assert_includes @out.string, "Nothing to change."
    refute_includes @out.string, "Would run"
  end

  def test_another_gh_compatible_command_runs_instead_of_gh
    machine = FakeMachine.new(gh: ["my-gh"])

    assert_equal 0, run_cli(SLUG, "--public", "--gh", "my-gh", machine: machine)

    assert(machine.commands.any? { |c| c.first == "my-gh" })
    refute(machine.commands.any? { |c| c.first == "gh" })
  end

  def test_the_gh_option_may_carry_arguments
    machine = FakeMachine.new(gh: ["env", "GH_HOST=github.com"])

    run_cli(SLUG, "--public", "--gh", "env GH_HOST=github.com", machine: machine)

    assert_includes machine.commands.first, "GH_HOST=github.com"
  end

  def test_says_on_stderr_what_it_is_about_to_do_before_each_write
    run_cli(SLUG, "--public")

    assert_equal @machine.writes.size, @err.string.lines.grep(/\AAbout to /).size
  end

  def test_a_failing_command_exits_1_with_its_message
    @machine.fail_with(["gh", "repo", "create"], "HTTP 422: name already exists")

    assert_equal 1, run_cli(SLUG, "--public")

    assert_includes @err.string, "HTTP 422: name already exists"
  end

  def test_a_failing_issue_policy_update_prints_the_web_ui_step_and_exits_1
    @machine.fail_with(["gh", "api", "graphql", "--input", "-"], "GraphQL: not available")

    assert_equal 1, run_cli(SLUG, "--public")

    assert_includes @err.string, "Settings"
    assert_includes @err.string, "Creation allowed by"
  end

  def test_bad_usage_exits_2
    assert_equal 2, run_cli
    assert_equal 2, run_cli("not-a-slug", "--public")
    assert_equal 2, run_cli(SLUG, "--public", "--private")
    assert_equal 2, run_cli(SLUG, "--bogus")
    assert_equal 2, run_cli(SLUG, "--public", "--discussions", "maybe")
  end

  def test_help_prints_the_man_page_and_exits_0
    assert_equal 0, run_cli("--help")
    assert_equal "HELP TEXT\n", @out.string
  end
end
