# frozen_string_literal: true

require "time"
require_relative "command_failed"

module RepoSetup
  # Keeps comments on a public repository to collaborators with GitHub's
  # interaction limit, which stops comments on the whole repository. A limit ends, so
  # one with less than 60 days left is renewed, for the longest time GitHub
  # takes. The limit of an organization or an account covers its
  # repositories, and GitHub then refuses one on the repository, so this
  # only says what to run when the owner's limit needs setting or renewing.
  # A private repository is left alone. An account that isn't an admin of the
  # repository can't read the limit, and gets a "To do" line that says it
  # wasn't checked.
  class InteractionLimit
    # The fewest days a limit may have left without being renewed.
    MINIMUM_DAYS = 60
    # The place in the web interface to set the limit, for a person to follow
    # when the call that does it fails.
    STEP = "In the repository's Settings, under Moderation options, Interaction limits, limit interactions to " \
           "repository collaborators for 6 months. GitHub answers 409 while the organization or account that " \
           "owns the repository has a limit, which is in its own Settings, under Moderation."

    # `now` is the time that a limit's days left are counted from.
    def initialize(name:, visibility:, github:, report:, now: Time.now)
      @name = name
      @visibility = visibility
      @github = github
      @report = report
      @now = now
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no limit.
    def call(repo)
      return if repo.fetch("private") { @visibility == "private" }

      limit = repo.empty? ? {} : @github.interaction_limit(@name)
      return unreadable if limit.nil?

      %w[organization user].include?(limit["origin"]) ? check_owners(limit) : keep(limit)
    end

    private

    def keep(limit)
      return @report.unchanged("only collaborators can comment, until #{ends(limit)}") if right?(limit)

      @github.limit_interactions(@name)
      @report.changed(change(limit))
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{STEP}"
    end

    def change(limit)
      return "limited who can comment to collaborators for six months" if limit.empty?
      return "renewed the limit on comments, which ends #{ends(limit)}, for six months" if collaborators_only?(limit)

      "limited who can comment to collaborators for six months (was #{limit['limit']} until #{ends(limit)})"
    end

    def check_owners(limit)
      organization = limit["origin"] == "organization"
      kind = organization ? "organization" : "account"
      return @report.unchanged("only collaborators can comment, under the #{kind}'s limit, until #{ends(limit)}") if right?(limit)

      who = organization ? "as an owner of #{@name.owner}" : "signed in to gh as #{@name.owner}"
      refresh, set = @github.owner_limit_commands(@name.owner, organization: organization)
      @report.todo("The #{kind} #{@name.owner} #{shortfall(limit)}, and GitHub refuses a limit on the repository " \
                   "while the #{kind} has one. To #{collaborators_only?(limit) ? 'renew' : 'set'} it, run #{who}: " \
                   "#{refresh}, then #{set}. That limits every public repository of #{@name.owner}.", drift: true)
    end

    def shortfall(limit)
      unless collaborators_only?(limit)
        return "lets more than collaborators comment (#{limit['limit']}, until #{ends(limit)})"
      end

      "lets only collaborators comment until #{ends(limit)}, less than #{MINIMUM_DAYS} days from now"
    end

    def right?(limit)
      collaborators_only?(limit) && Time.iso8601(limit["expires_at"]) - @now >= MINIMUM_DAYS * 86_400
    end

    def collaborators_only?(limit) = limit["limit"] == "collaborators_only"

    def ends(limit) = Time.iso8601(limit["expires_at"]).utc.strftime("%Y-%m-%d")

    def unreadable
      @report.todo("Who can comment was not checked, because GitHub lets only an admin of the repository read " \
                   "the limit.", audit: true)
    end
  end
end
