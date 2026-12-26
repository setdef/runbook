# frozen_string_literal: true

module RepoSetup
  # Whether setdef/Cutter's GitHub App is installed on a repository. An
  # installation that covers all of the organization's repositories, the usual
  # one, needs nothing per repository. For an installation that covers only
  # selected repositories, this checks the list, and says under "To do" where to
  # add the repository by hand: GitHub adds a repository to an App's
  # installation only for a token that a GitHub App issued or a fine-grained
  # personal access token, not for the token `gh auth login` gives a person.
  # When GitHub won't tell the account, it says under "To do" that it didn't
  # check, which the audit prints without calling it drift.
  class AppInstallation
    # Where to install the App in an organization that lacks it.
    INSTALL_GUIDE = "github/register_app/README.md"

    # `app_id` is the App's ID, from the site file.
    def initialize(name:, app_id:, github:, report:)
      @name = name
      @app_id = app_id
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case no installation has it yet.
    def call(repo)
      installations = @github.app_installations(@name.owner)
      return unchecked("GitHub lists the Apps installed in #{@name.owner} only to its owners") unless installations

      installation = installations.find { |found| found["app_id"] == @app_id }
      return missing_app unless installation

      check(installation, repo)
    end

    private

    def check(installation, repo)
      if installation["repository_selection"] == "all"
        return @report.unchanged("the App is installed on every repository of #{@name.owner}")
      end

      names = repo.empty? ? [] : @github.installation_repositories(installation["id"])
      return unchecked("GitHub didn't let this account list the repositories of the App's installation") unless names
      return @report.unchanged("the App is installed on #{@name}") if names.any? { |full| full.casecmp?(@name.to_s) }

      @report.todo("The App #{@app_id} isn't installed on #{@name}. Add the repository by hand: open " \
                   "#{installation['html_url']}, and pick #{@name} under Repository access. GitHub adds a repository " \
                   "to an installation only for a token that a GitHub App issued or a fine-grained token, not for " \
                   "gh's sign-in.", drift: true)
    end

    def missing_app
      @report.todo("The App #{@app_id} isn't installed in #{@name.owner}. Install it on #{@name}, as #{INSTALL_GUIDE} " \
                   "says, and check that app_id in github.yml is the App's ID.", drift: true)
    end

    def unchecked(reason)
      @report.todo("Whether the App #{@app_id} is installed on #{@name} was not checked: #{reason}.", audit: true)
    end
  end
end
