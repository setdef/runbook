# frozen_string_literal: true

require_relative "command_failed"
require_relative "repository_owner"

module RepoSetup
  # The collaborators of one repository and their roles. `wanted` maps each
  # account name to one of GitHub's roles (pull, triage, push, maintain,
  # admin). Sets each role that differs, and reports anyone else with a role.
  # It removes no one. On a personal account's repository, where GitHub gives
  # the owner admin and every collaborator push, it reports any other role
  # under "To do" and sends nothing for it.
  class CollaboratorRoles
    # GitHub reports the roles pull and push as read and write.
    REPORTED_AS = { "pull" => "read", "push" => "write" }.freeze
    # The line that follows a failed role change, as a `format` string with the account's
    # `login` and the `role`, naming the place in the web interface to make the change.
    BY_HAND = "Do this by hand: in the repository's Settings, under Collaborators, give %<login>s the role %<role>s."

    def initialize(name:, github:, wanted:, report:)
      @name = name
      @github = github
      @wanted = wanted
      @report = report
    end

    # Why the account `gh` is signed in as may not create the repository, or
    # nil when it may. GitHub makes whoever creates a repository its admin,
    # so an account the config gives a lower role may not.
    def creator_refusal
      role = @wanted.find { |login, _| same?(login, signed_in) }&.last
      return if role.nil? || role == "admin"

      "gh is signed in as #{signed_in}, which github.yml lists as #{role}. GitHub makes whoever creates a " \
        "repository its admin, so sign in with a person's account (gh auth login) to run this."
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it.
    def call(repo)
      @owner = RepositoryOwner.of(repo, @name, @github)
      @invitations = @github.pending_invitations(@name)
      @wanted.each { |login, role| apply(login, role) }
      report_unlisted
    end

    private

    def signed_in = @signed_in ||= @github.signed_in_login

    def same?(one, other) = one.casecmp?(other)

    def apply(login, role)
      return ungrantable(login, role) unless @owner.grantable?(login, role)

      current = @owner.owns?(login) ? "admin" : @github.collaborator_role(@name, login)
      return @report.unchanged("#{login} is #{role}") if current == REPORTED_AS.fetch(role, role)
      return pending(login, role) if invited_as?(login, role)

      invited = @github.set_collaborator_role(@name, login, @owner.personal ? nil : role)
      @report.changed(invited ? "invited #{login} as #{role}; they must accept the invitation" : "set #{login} to #{role} (was #{current})")
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\n#{format(BY_HAND, login: login, role: role)}"
    end

    def ungrantable(login, role)
      @report.todo("The site file lists #{login} as #{role}, but #{ungrantable_reason(login)}. So new_repo_setup.rb " \
                   "sets no role for #{login}. #{ungrantable_fix(login)}", drift: true)
    end

    def ungrantable_reason(login)
      return "#{login} owns #{@name}, and GitHub gives the owner of a personal account's repository the role admin" if @owner.owner?(login)

      "#{@owner.login} is a personal account, and GitHub gives every collaborator on a personal account's repository " \
        "the role push, which it reports as write"
    end

    def ungrantable_fix(login)
      return "List #{login} as admin in the site file, or leave them out." if @owner.owner?(login)

      "List #{login} as push in the site file, or transfer the repository to an organization."
    end

    def invited_as?(login, role)
      @invitations.any? { |invited, given| same?(invited, login) && given == REPORTED_AS.fetch(role, role) }
    end

    def pending(login, role)
      @report.unchanged("#{login} has an open invitation as #{role}")
      @report.todo("#{login} hasn't accepted the invitation to be #{role}. It stays open until they do.", audit: true)
    end

    def report_unlisted
      @github.direct_collaborators(@name).each do |login, role|
        next if same?(login, signed_in) || @owner.owns?(login) ||
                @wanted.keys.any? { |listed| same?(listed, login) }

        @report.todo("#{login} has the role #{role}, which github.yml doesn't list. Add #{login} to github.yml, " \
                     "or remove them under Settings, Collaborators. new_repo_setup.rb removes no one.", drift: true)
      end
    end
  end
end
