# frozen_string_literal: true

require "shellwords"

module RepoSetup
  # The command that runs one of the runbook's scripts, with the absolute
  # path of the script and of the project file, so that a person can run it
  # from any folder. `options` go between the two, as given.
  module Scripts
    # The repository's root folder, as an absolute path.
    ROOT = File.expand_path("../../..", __dir__)
    # The new-repository script, relative to ROOT.
    NEW_REPO_SETUP = "github/new_repo_setup/new_repo_setup.rb"

    def self.command(script, project_file, options = [])
      Shellwords.join(["ruby", File.join(ROOT, script), *options, project_file])
    end
  end
end
