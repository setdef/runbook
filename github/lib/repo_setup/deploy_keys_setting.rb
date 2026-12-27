# frozen_string_literal: true

require_relative "command_failed"
require_relative "repository_owner"

module RepoSetup
  # Keeps deploy keys allowed in the organization that owns a repository whose
  # releases go to a tap or a bucket, since setdef/Cutter pushes there with
  # one. A personal account always allows them. GitHub shows the setting only
  # to an owner of the organization and leaves it out for some accounts; a
  # "no" shown to anyone else may not be the real value, so only an owner's
  # counts. Other accounts get a "To do" line that says it wasn't checked,
  # which the audit prints without calling it drift.
  class DeployKeysSetting
    # What allowing deploy keys lets people do, said before the call that does it.
    CONSEQUENCE = "Whoever administers a repository of %<org>s can then add a deploy key to that repository, and " \
                  "such a key doesn't end."
    # The place in the web interface to allow deploy keys, for a person to
    # follow when the call that does it fails.
    STEP = "in the organization's Settings, under Member privileges, Deploy keys, click Enabled, then Save"

    # `log` is where the consequence of allowing deploy keys is said.
    def initialize(name:, github:, report:, log:)
      @name = name
      @org = name.owner
      @github = github
      @report = report
      @log = log
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it.
    def call(repo)
      return if RepositoryOwner.of(repo, @name, @github).personal

      case @github.deploy_keys_allowed?(@org)
      when true then @report.unchanged("the organization #{@org} allows deploy keys")
      when false then @github.organization_owner?(@org) ? allow : unreadable
      else unreadable
      end
    end

    private

    def allow
      @log.puts "About to allow deploy keys in #{@org}. #{format(CONSEQUENCE, org: @org)}" unless @report.dry_run?
      @github.allow_deploy_keys(@org)
      @report.changed("allowed deploy keys in the organization #{@org}")
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand, as an owner of #{@org}: #{STEP}. Or run: " \
                           "#{@github.allow_deploy_keys_command(@org)}"
    end

    def unreadable
      @report.todo("Whether the organization #{@org} allows deploy keys was not checked, because GitHub shows that " \
                   "only to an owner of the organization. As an owner, run #{@github.organization_scope_command}, " \
                   "then run this again. To allow them, which only an owner can: " \
                   "#{@github.allow_deploy_keys_command(@org)}. #{format(CONSEQUENCE, org: @org)}", audit: true)
    end
  end
end
