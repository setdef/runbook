# frozen_string_literal: true

module RepoSetup
  # The account that owns a repository: an organization, or a personal
  # account. GitHub gives a personal account's repository two levels of
  # access, the owner's and a collaborator's, where an organization's
  # repository has roles.
  RepositoryOwner = Data.define(:login, :personal) do
    # The owner as GitHub's answer for the repository, `repo`, names it, or,
    # when `repo` is empty because a dry run has not created the repository,
    # as GitHub describes the account in the repository's name.
    def self.of(repo, name, github)
      owner = repo["owner"]
      return new(login: owner["login"], personal: owner["type"] == "User") if owner

      new(login: name.owner, personal: github.account_type(name.owner) == "User")
    end

    # Whether GitHub can give `login` the role `role` on the repository. On a
    # personal account's repository the owner has admin, and every
    # collaborator has push.
    def grantable?(login, role)
      return true unless personal

      role == (owner?(login) ? "admin" : "push")
    end

    # Whether `login` owns a personal account's repository, where the owner is
    # always its admin. Nothing asks GitHub, which has no such repository in a
    # dry run before the first run.
    def owns?(login) = personal && owner?(login)

    # Whether `login` is the owner's account. GitHub ignores letter case in
    # account names, so this does too.
    def owner?(login) = login.casecmp?(self.login)
  end
end
