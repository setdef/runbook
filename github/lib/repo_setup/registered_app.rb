# frozen_string_literal: true

module RepoSetup
  # A GitHub App that GitHub has registered, with its private key. `inspect`
  # and `to_s` leave the key out, so printing the App never prints it.
  RegisteredApp = Data.define(:id, :slug, :name, :html_url, :pem) do
    # The page where a person installs the App and picks its repositories.
    def install_url = "https://github.com/apps/#{slug}/installations/new"

    def inspect = "#<RepoSetup::RegisteredApp #{name} (ID #{id}, slug #{slug})>"
    alias_method :to_s, :inspect
  end
end
