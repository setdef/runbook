# frozen_string_literal: true

require_relative "request"
require_relative "request_failed"

module ForumSetup
  # The GitHub repository a project declares, which GitHub answers for
  # without a key at `GET /repos/ORG/NAME`. A private repository answers 404
  # to everyone, so the answer is a clue and never a reason to stop.
  class GithubRepository
    API = "https://api.github.com/repos"

    def initialize(name, gateway:)
      @name = name
      @gateway = gateway
    end

    # A line for the report when GitHub does not answer 200, or nil.
    def to_do
      status = @gateway.call(request).status
      "#{request.url} answered #{status}. #{hint}" unless status == 200
    rescue RequestFailed => error
      "#{@name} was not checked: #{error.message}. #{hint}"
    end

    private

    def request
      Request.new(verb: "GET", url: "#{API}/#{@name}", headers: { "User-Agent" => "setdef-runbook" }, body: nil)
    end

    def hint
      "Run the repository setup if #{@name} has not been created: ruby github/new_repo_setup/new_repo_setup.rb PROJECT_FILE"
    end
  end
end
