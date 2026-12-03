# frozen_string_literal: true

require_relative "request"
require_relative "request_failed"
require_relative "scripts"

module ForumSetup
  # The GitHub repository a project declares, which GitHub answers for
  # without a key at `GET /repos/ORG/NAME`. GitHub answers 404 for a private
  # repository to a request with no key, so the answer is a clue and never a
  # reason to stop. It says on `log` what it is about to ask before it asks.
  class GithubRepository
    # The address of GitHub's repositories, which a repository's ORG/NAME follows.
    API = "https://api.github.com/repos"

    # `project_file` is the project file's absolute path, for the command in the hint.
    def initialize(name, gateway:, project_file:, log:)
      @name = name
      @gateway = gateway
      @project_file = project_file
      @log = log
    end

    # A line for the report when GitHub does not answer 200, or nil.
    def to_do
      @log.puts "About to ask GitHub whether the repository #{@name} exists: GET #{request.url}"
      status = @gateway.call(request).status
      "GitHub answered #{status}, not 200, for #{request.url}. #{hint}" unless status == 200
    rescue RequestFailed => error
      "The repository #{@name} was not checked: #{error.message}. #{hint}"
    end

    private

    def request
      Request.new(verb: "GET", url: "#{API}/#{@name}", headers: { "User-Agent" => "setdef-runbook" }, body: nil)
    end

    def hint
      "If #{@name} doesn't exist yet, run the repository setup: " \
        "#{Scripts.command('github/new_repo_setup/new_repo_setup.rb', @project_file)}"
    end
  end
end
