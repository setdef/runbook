# frozen_string_literal: true

require "shellwords"

module ForumSetup
  # The command that runs one of the runbook's scripts, with the absolute
  # path of the script and of the project file, so that a person can run it
  # from any folder.
  module Scripts
    # The repository's root folder, as an absolute path.
    ROOT = File.expand_path("../../..", __dir__)

    def self.command(script, project_file)
      Shellwords.join(["ruby", File.join(ROOT, script), project_file])
    end
  end
end
