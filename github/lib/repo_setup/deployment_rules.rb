# frozen_string_literal: true

require_relative "command_failed"

module RepoSetup
  # The deployment rules of one of a repository's environments: the refs whose
  # runs GitHub lets use it. It adds each rule that is missing, and removes
  # none: one it wasn't given is reported under "To do".
  class DeploymentRules
    # The deployment branch policy that lets only the refs the rules match use
    # the environment.
    RULES_ONLY = { "protected_branches" => false, "custom_branch_policies" => true }.freeze

    # `name` is the repository and `environment` the environment's name.
    # `rules` are pairs of a name pattern and the type of ref it matches.
    # `risk` is what a rule it wasn't given lets happen, as a `format` string
    # with the `type` of ref. `step` is what a person does in the web
    # interface when adding a rule fails.
    def initialize(name:, environment:, rules:, risk:, step:, github:, report:)
      @name = name
      @environment = environment
      @rules = rules
      @risk = risk
      @step = step
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case the environment has no rule.
    def call(repo)
      existing = repo.empty? ? [] : @github.deployment_rules(@name, @environment)
      @rules.each { |rule| existing.include?(rule) ? keep(*rule) : add(*rule) }
      (existing - @rules).each { |pattern, type| report_other(pattern, type) }
    end

    private

    def keep(pattern, type) = @report.unchanged("the environment #{@environment} lets the #{type} #{pattern} use it")

    def add(pattern, type)
      guarded { @github.create_deployment_rule(@name, @environment, pattern, type) }
      @report.changed("added the deployment #{type} rule #{pattern} to the environment #{@environment}")
    end

    def report_other(pattern, type)
      @report.todo("The environment #{@environment} also lets the #{type} #{pattern} use it, which new_repo_setup.rb " \
                   "doesn't add, so it was left as it is. #{format(@risk, type: type)}: remove the rule in the " \
                   "repository's Settings, under Environments, #{@environment}, unless it should.", drift: true)
    end

    def guarded
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{@step}"
    end
  end
end
