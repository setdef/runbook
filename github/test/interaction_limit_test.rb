# frozen_string_literal: true

require_relative "test_helper"
require "time"

# What the setup and the audit do about who can comment on a public
# repository's issues.
class InteractionLimitTest < Minitest::Test
  SLUG = "setdef/widget"
  PUT = ["gh", "api", "-X", "PUT", "repos/#{SLUG}/interaction-limits", "-f", "limit=collaborators_only",
         "-f", "expiry=six_months"].freeze
  ORG_COMMAND = "gh api -X PUT orgs/setdef/interaction-limits -f limit\\=collaborators_only -f expiry\\=six_months"
  NOW = Time.utc(2027, 1, 1)

  def setup
    @machine = FakeMachine.new.with_repository(SLUG)
    @report = RepoSetup::Report.new(dry_run: false)
  end

  def limit_comments(repo = { "private" => false }, visibility: "public", now: Time.now, runner: @machine)
    RepoSetup::InteractionLimit.new(name: RepoSetup::RepositoryName.parse(SLUG), visibility: visibility,
                                    github: RepoSetup::Github.new(runner: runner), report: @report, now: now).call(repo)
  end

  def answer(expires_at, limit: "collaborators_only", origin: "repository")
    body = JSON.generate("limit" => limit, "origin" => origin, "expires_at" => expires_at.iso8601)
    Class.new do
      define_method(:writes) { @writes ||= [] }
      define_method(:call) do |argv, write: false, input: nil|
        writes << argv if write
        RepoSetup::CommandResult.new(stdout: write ? "" : body, stderr: "", success: true)
      end
    end.new
  end

  def date(days) = (Time.now.utc + (days * 86_400)).strftime("%Y-%m-%d")

  def test_a_repository_with_no_limit_gets_one_for_the_longest_time
    limit_comments

    assert_equal [PUT], @machine.writes
    assert_includes @report.to_s, "Changed: limited who can comment to collaborators for six months"
  end

  def test_a_limit_with_exactly_60_days_left_is_left_alone
    runner = answer(NOW + (60 * 86_400))

    limit_comments(now: NOW, runner: runner)

    assert_empty runner.writes
    assert_includes @report.to_s, "Already: only collaborators can comment, until 2027-03-02"
  end

  def test_a_limit_a_second_short_of_60_days_is_renewed
    runner = answer(NOW + (60 * 86_400) - 1)

    limit_comments(now: NOW, runner: runner)

    assert_equal [PUT], runner.writes
    assert_includes @report.to_s, "Changed: renewed the limit on comments, which ends 2027-03-01, for six months"
  end

  def test_a_limit_that_admits_more_than_collaborators_is_replaced_however_long_it_lasts
    @machine.with_interaction_limit(SLUG, limit: "contributors_only", days_left: 180)

    limit_comments

    assert_equal "collaborators_only", @machine.interaction_limit(SLUG)["limit"]
    assert_includes @report.to_s, "Changed: limited who can comment to collaborators for six months " \
                                  "(was contributors_only until #{date(180)})"
  end

  def test_the_organizations_lasting_limit_to_collaborators_counts_as_right
    @machine.with_interaction_limit(SLUG, origin: "organization", days_left: 90)

    limit_comments

    assert_empty @machine.writes
    assert_includes @report.to_s, "Already: only collaborators can comment, under the organization's limit, " \
                                  "until #{date(90)}"
    assert_empty @report.differences
  end

  def test_the_organizations_limit_that_ends_soon_is_left_to_a_person_with_the_command_to_renew_it
    @machine.with_interaction_limit(SLUG, origin: "organization", days_left: 30)

    limit_comments

    assert_empty @machine.writes
    assert_equal ["To do: The organization setdef lets only collaborators comment until #{date(30)}, less than " \
                  "60 days from now, and GitHub refuses a limit on the repository while the organization has one. " \
                  "To renew it, run as an owner of setdef: gh auth refresh -h github.com -s admin:org, then " \
                  "#{ORG_COMMAND}. That limits every public repository of setdef."], @report.differences
  end

  def test_the_organizations_limit_that_admits_more_is_left_to_a_person_with_the_command_to_set_it
    @machine.with_interaction_limit(SLUG, origin: "organization", limit: "existing_users")

    limit_comments

    assert_empty @machine.writes
    line = @report.differences.fetch(0)
    assert_includes line, "lets more than collaborators comment (existing_users, until #{date(180)})"
    assert_includes line, "To set it, run as an owner of setdef"
    assert_includes line, ORG_COMMAND
  end

  def test_an_accounts_limit_is_set_signed_in_as_that_account
    @machine.with_interaction_limit(SLUG, origin: "user", days_left: 1)

    limit_comments

    line = @report.differences.fetch(0)
    assert_includes line, "The account setdef lets only collaborators comment until #{date(1)}"
    assert_includes line, "run signed in to gh as setdef: gh auth refresh -h github.com -s user, then " \
                          "gh api -X PUT user/interaction-limits "
  end

  def test_a_private_repository_is_not_asked
    limit_comments({ "private" => true })

    assert_empty @machine.commands
    assert_equal "Nothing to change.", @report.to_s
  end

  def test_a_dry_run_of_a_repository_that_does_not_exist_reads_nothing_and_would_set_the_limit
    runner = RepoSetup::DryRunRunner.new(@machine, out = StringIO.new)

    limit_comments({}, runner: runner)

    assert_empty @machine.commands
    assert_includes out.string, "repos/setdef/widget/interaction-limits"
  end

  def test_a_limit_the_account_may_not_read_is_not_checked_and_nothing_is_sent
    @machine.fail_with(["gh", "api", "repos/#{SLUG}/interaction-limits"], "gh: Must have admin rights (HTTP 403)")

    limit_comments

    assert_empty @machine.writes
    assert_empty @report.differences
    assert_equal ["To do: Who can comment was not checked, because GitHub lets only an admin of the repository " \
                  "read the limit."], @report.reminders
  end

  def test_an_empty_answer_is_no_limit
    runner = Object.new
    writes = []
    runner.define_singleton_method(:call) do |argv, write: false, input: nil|
      writes << argv if write
      RepoSetup::CommandResult.new(stdout: "", stderr: "", success: true)
    end

    limit_comments(runner: runner)

    assert_equal [PUT], writes
  end

  def test_a_refused_limit_says_where_to_set_it_by_hand
    @machine.fail_with(PUT, "gh: Conflict (HTTP 409)")

    error = assert_raises(RepoSetup::CommandFailed) { limit_comments }

    assert_includes error.message, "HTTP 409"
    assert_includes error.message, "Do this by hand: In the repository's Settings, under Moderation options"
  end
end
