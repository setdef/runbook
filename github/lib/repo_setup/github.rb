# frozen_string_literal: true

require "json"
require_relative "command_failed"

module RepoSetup
  # The GitHub calls this setup makes, through the `gh` command. `gh` is an
  # argument array, so another command that takes the same arguments can
  # stand in for it. Raises CommandFailed when a call fails, except where a
  # missing repository or branch is an answer.
  class Github
    UPDATE_REPOSITORY = "mutation($input: UpdateRepositoryInput!) { updateRepository(input: $input) { clientMutationId } }"
    READ_POLICY = "query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { issueCreationPolicy } }"

    def initialize(runner:, gh: ["gh"])
      @runner = runner
      @gh = gh
    end

    # GET /repos/ORG/NAME as a Hash, or nil when there is no such repository.
    def repository(name)
      result = run(["api", "repos/#{name}"], missing_ok: true)
      result && JSON.parse(result.stdout)
    end

    def create_repository(name, visibility:, description:)
      argv = ["repo", "create", name.to_s, "--#{visibility}"]
      argv.push("--description", description) if description
      run(argv, write: true)
    end

    # PATCH /repos/ORG/NAME with the settings in `body`.
    def update_repository(name, body)
      run(["api", "-X", "PATCH", "repos/#{name}", "--input", "-"], stdin: JSON.generate(body), write: true)
    end

    def branch?(name, branch)
      !run(["api", "repos/#{name}/branches/#{branch}"], missing_ok: true).nil?
    end

    # "ALL" or "COLLABORATORS_ONLY". REST does not return it.
    def issue_creation_policy(name)
      body = { query: READ_POLICY, variables: { owner: name.owner, name: name.name } }
      graphql(body).dig("data", "repository", "issueCreationPolicy")
    end

    # The GraphQL updateRepository mutation, for the settings REST can't change.
    def update_settings(repository_id, input)
      graphql({ query: UPDATE_REPOSITORY, variables: { input: { repositoryId: repository_id }.merge(input) } }, write: true)
    end

    private

    def graphql(body, write: false)
      result = run(["api", "graphql", "--input", "-"], stdin: JSON.generate(body), write: write)
      answer = result.stdout.empty? ? {} : JSON.parse(result.stdout)
      raise CommandFailed, "GitHub's GraphQL API answered: #{answer['errors'].inspect}" if answer["errors"]

      answer
    end

    def run(args, stdin: nil, write: false, missing_ok: false)
      argv = [*@gh, *args]
      result = @runner.call(argv, stdin: stdin, write: write)
      return result if result.success?
      return nil if missing_ok && result.stderr.include?("HTTP 404")

      raise CommandFailed, "#{argv.first(4).join(' ')} failed: #{result.stderr.strip}"
    end
  end
end
