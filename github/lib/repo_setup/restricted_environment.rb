# frozen_string_literal: true

require_relative "command_failed"
require_relative "deployment_rules"

module RepoSetup
  # An environment of a repository that only the refs its deployment rules
  # match may use. It creates the environment when it is missing, changes only
  # the protection settings that differ, and has DeploymentRules add each
  # missing rule and report any other.
  class RestrictedEnvironment
    # `name` is the repository and `environment` the environment's name.
    # `rules`, `risk`, and `step` are as DeploymentRules takes them; `step`
    # also covers a failure to create or restrict the environment. `holds` is
    # RunHolds::Kept or RunHolds::Removed.
    def initialize(name:, environment:, rules:, risk:, step:, holds:, github:, report:)
      @name = name
      @environment = environment
      @step = step
      @holds = holds
      @github = github
      @report = report
      @deployment_rules = DeploymentRules.new(name: name, environment: environment, rules: rules, risk: risk,
                                              step: step, github: github, report: report)
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no environment.
    def call(repo)
      restrict(repo.empty? ? nil : @github.environment(@name, @environment))
      @deployment_rules.call(repo)
    end

    private

    def restrict(current)
      changes = current ? differences(current) : { "created the environment #{@environment}" => {} }
      return @report.unchanged(@holds.settled(@environment)) if changes.empty?

      body = changes.values.reduce({ deployment_branch_policy: DeploymentRules::RULES_ONLY }, :merge)
      guarded { @github.update_environment(@name, @environment, body) }
      changes.each_key { |change| @report.changed(change) }
    end

    # What `current`, GitHub's answer for the environment, needs changed: each
    # change in words, with the fields that make it. Every change also sends
    # the deployment branch policy, since GitHub's page doesn't say what a PUT
    # without one leaves.
    def differences(current)
      changes = @holds.changes(current, @environment)
      unless current["deployment_branch_policy"] == DeploymentRules::RULES_ONLY
        changes["let only the refs that match its deployment rules use the environment #{@environment}"] = {}
      end
      changes
    end

    def guarded
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{@step}"
    end
  end
end
