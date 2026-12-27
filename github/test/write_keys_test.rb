# frozen_string_literal: true

require_relative "publisher_runs"

# What new_repo_setup.rb and the audit say about a repository's deploy keys
# that may write.
class WriteKeysTest < Minitest::Test
  include PublisherRuns

  TAP = "setdef/homebrew-tap"
  TITLE = "Cutter, for the releases of #{SLUG}".freeze

  def project_file(name, *keys)
    path = File.join(@home, "#{name}.yml")
    File.write(path, "github:\n  repository: setdef/#{name}\n  visibility: public\n#{keys.map { "  #{_1}\n" }.join}")
    path
  end

  def settled(slug)
    @machine.with_repository(slug, **SETTLED).with_interaction_limit(slug)
    TAG_RULESETS.each { |ruleset| @machine.with_ruleset(slug, ruleset) }
    @machine.branch(slug, "trunk")
  end

  def audit(*files)
    RepoSetup::AuditCli.new(files, help: "", default_config: @config, default_projects: @home, home: @home,
                                   cwd: @home, out: @out, err: @err, runner: @machine).run
  end

  def tap_with_key(title)
    settled(TAP)
    @machine.with_deploy_key(TAP, title)
    project_file("homebrew-tap")
  end

  def drift(title, slug)
    "  To do: The deploy key #{title.inspect} may write to #{slug}, and no project file accounts for it."
  end

  def test_the_audit_reports_a_key_that_may_write_as_drift_and_removes_no_key
    write_project
    settled_repository
    @machine.with_deploy_key(SLUG, "a laptop")

    assert_equal 1, run_audit

    assert_includes @out.string, drift("a laptop", SLUG)
    assert_empty @machine.writes
  end

  def test_a_key_that_may_only_read_is_no_drift
    write_project
    settled_repository
    @machine.with_deploy_key(SLUG, "a laptop", read_only: true)

    assert_equal 0, run_audit, @out.string
  end

  def test_the_key_of_a_project_that_publishes_to_the_tap_is_accounted_for
    tap = tap_with_key(TITLE)
    settled_repository
    @machine.with_deploy_keys_setting("setdef", true)

    assert_equal 0, audit(tap, @project), @out.string
  end

  def test_the_owner_and_name_in_a_key_title_are_matched_in_any_letter_case
    tap = tap_with_key("Cutter, for the releases of SetDef/Widget")
    settled_repository

    assert_equal 0, audit(tap, @project), @out.string
  end

  def test_the_key_of_a_project_that_does_not_publish_there_is_drift
    write_project("scoop: true")
    tap = tap_with_key(TITLE)
    settled_repository

    assert_equal 1, audit(tap, @project)

    assert_includes @out.string, drift(TITLE, TAP)
  end

  def test_the_key_of_another_owners_project_is_drift
    other = File.join(@home, "other.yml")
    File.write(other, "github:\n  repository: acme/widget\n  visibility: public\n  homebrew: true\n")
    @machine.with_personal_account("acme")
    settled("acme/widget")
    tap = tap_with_key("Cutter, for the releases of acme/widget")

    assert_equal 1, audit(tap, other)

    assert_includes @out.string, drift("Cutter, for the releases of acme/widget", TAP)
  end

  def test_a_key_of_a_project_with_no_file_given_is_not_checked
    tap = tap_with_key(TITLE)

    assert_equal 0, audit(tap), @out.string

    assert_includes @out.string, "  To do: Whether the deploy key #{TITLE.inspect}, which may write to #{TAP}, is " \
                                 "accounted for was not checked, because no project file for #{SLUG} was given."
  end

  def test_a_key_with_cutters_title_on_a_repository_that_is_no_tap_or_bucket_is_drift
    settled_repository
    @machine.with_deploy_key(SLUG, TITLE)

    assert_equal 1, run_audit

    assert_includes @out.string, drift(TITLE, SLUG)
  end

  def test_a_title_of_two_lines_is_one_key
    tap = tap_with_key("#{TITLE}\n#{TITLE}")
    settled_repository

    assert_equal 1, audit(tap, @project)

    assert_includes @out.string, drift("#{TITLE}\n#{TITLE}", TAP)
  end

  def test_keys_that_github_does_not_show_are_not_checked_by_either_script
    settled_repository
    @machine.repositories[SLUG]["permissions"] = { "admin" => false }

    assert_equal 0, run_setup
    assert_equal 0, run_audit, @out.string

    assert_equal 2, @out.string.scan("The deploy keys of #{SLUG} were not checked, because GitHub did not let this " \
                                     "account read them.").size
  end

  def test_the_setup_reports_a_write_key_of_a_publishing_project_and_removes_no_key
    settled_repository
    @machine.with_deploy_key(SLUG, "a laptop")

    assert_equal 0, run_setup

    assert_includes @out.string, drift("a laptop", SLUG).lstrip
    assert_equal ["a laptop"], @machine.repositories[SLUG]["deploy_keys"].map { _1["title"] }
  end

  def test_the_setup_says_nothing_about_keys_for_a_project_that_publishes_to_neither
    write_project
    settled_repository
    @machine.with_deploy_key(SLUG, "a laptop")

    assert_equal 0, run_setup

    refute_includes @out.string, "deploy key"
    refute(@machine.commands.any? { |argv| argv.any? { _1.include?("/keys") } })
  end

  def test_a_dry_run_reads_no_keys_of_a_repository_that_does_not_exist
    assert_equal 0, run_setup("--dry-run")

    refute(@machine.commands.any? { |argv| argv.any? { _1.include?("/keys") } })
  end
end
