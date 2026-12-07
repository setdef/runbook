# frozen_string_literal: true

require_relative "command_failed"
require_relative "release_line"
require_relative "release_refs"

module RepoSetup
  # The environment that holds the private key of setdef/Cutter's GitHub App,
  # which only the jobs that name it can read. Cutter's release job names it
  # in every run, for trunk, a release branch, or a version tag, so it must
  # hold no run: no required reviewer and no wait timer. Its deployment rules
  # let exactly those refs use it, since GitHub matches each rule against the
  # ref of the run. The rules come from ReleaseRefs, as the tag rulesets'
  # patterns do.
  #
  # It creates the environment when it is missing, changes only the
  # protection settings that differ, and adds each missing rule. It removes
  # no rule: one it didn't add is reported under "To do". It stores the
  # App's private key as the environment's secret only when the environment
  # lacks the secret, and never replaces one: GitHub never gives a secret's
  # value back, so the script can't tell an old key from the right one.
  class ReleaseEnvironment
    # The environment's name, which the calling workflow passes to Cutter as
    # `app-environment`.
    NAME = "release"
    # The secret that holds the App's private key, which the calling workflow
    # passes to Cutter as `app-private-key`.
    KEY_SECRET = "RELEASE_APP_PRIVATE_KEY"
    # The deployment rules, each a name pattern and the type of ref it matches.
    RULES = [[ReleaseLine::TRUNK, "branch"], [ReleaseRefs::RELEASE_BRANCH, "branch"],
             [ReleaseRefs::VERSION_TAG, "tag"]].freeze
    # The deployment branch policy that lets only the refs the rules match use
    # the environment.
    RULES_ONLY = { "protected_branches" => false, "custom_branch_policies" => true }.freeze
    # The place in the web interface to set the environment up, for a person to follow when a
    # call that does it fails.
    STEP = "In the repository's Settings, under Environments, open #{NAME} (click New environment to create it), " \
           "clear Required reviewers and Wait timer, choose \"Selected branches and tags\" under Deployment branches " \
           "and tags, and add the branch rules #{ReleaseLine::TRUNK} and #{ReleaseRefs::RELEASE_BRANCH} and the tag " \
           "rule #{ReleaseRefs::VERSION_TAG}.".freeze
    # The place in the web interface to store the key, for a person to follow when the call
    # that does it fails.
    KEY_STEP = "In the repository's Settings, under Environments, #{NAME}, Environment secrets, click Add secret, " \
               "name it #{KEY_SECRET}, and paste the whole private key, every line of it."

    # `key` is the App's private key, as an AppKey place, which is read only
    # when the secret is stored; nil for the audit, which stores nothing.
    def initialize(name:, github:, report:, key:)
      @name = name
      @key = key
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no environment.
    def call(repo)
      environment = repo.empty? ? nil : @github.environment(@name, NAME)
      protect(environment)
      add_rules(repo.empty? ? [] : @github.deployment_rules(@name, NAME))
      store_key(!repo.empty? && @github.environment_secret?(@name, NAME, KEY_SECRET))
    end

    private

    def protect(environment)
      changes = environment ? differences(environment) : { "created the environment #{NAME}" => {} }
      if changes.empty?
        return @report.unchanged("the environment #{NAME} has no required reviewer and no wait timer, and only " \
                                 "the refs that match its deployment rules may use it")
      end

      body = changes.values.reduce({ deployment_branch_policy: RULES_ONLY }, :merge)
      guarded { @github.update_environment(@name, NAME, body) }
      changes.each_key { |change| @report.changed(change) }
    end

    # What `environment`, GitHub's answer for it, needs changed: each change
    # in words, with the fields that make it. Every change also sends the
    # deployment branch policy, since GitHub's page doesn't say what a PUT
    # without one leaves.
    def differences(environment)
      rules = environment.fetch("protection_rules", [])
      changes = {}
      changes["removed the environment #{NAME}'s required reviewers"] = { reviewers: [] } if rules.any? { reviewers?(_1) }
      changes["turned off the environment #{NAME}'s wait timer"] = { wait_timer: 0 } if rules.any? { waits?(_1) }
      unless environment["deployment_branch_policy"] == RULES_ONLY
        changes["let only the refs that match its deployment rules use the environment #{NAME}"] = {}
      end
      changes
    end

    def reviewers?(rule) = rule["type"] == "required_reviewers" && rule["reviewers"].to_a.any?

    def waits?(rule) = rule["type"] == "wait_timer" && rule["wait_timer"].to_i.positive?

    def add_rules(existing)
      RULES.each { |rule| existing.include?(rule) ? keep(*rule) : add(*rule) }
      (existing - RULES).each { |pattern, type| report_other(pattern, type) }
    end

    def keep(pattern, type) = @report.unchanged("the environment #{NAME} lets the #{type} #{pattern} use it")

    def add(pattern, type)
      guarded { @github.create_deployment_rule(@name, NAME, pattern, type) }
      @report.changed("added the deployment #{type} rule #{pattern} to the environment #{NAME}")
    end

    def store_key(stored)
      return @report.unchanged("the environment #{NAME} has the secret #{KEY_SECRET}") if stored

      guarded(KEY_STEP) { @github.set_environment_secret(@name, NAME, KEY_SECRET, @key) } if @key
      @report.changed("stored the App's private key from #{@key || 'app_key in github.yml'} as the secret " \
                      "#{KEY_SECRET} of the environment #{NAME}")
    end

    def report_other(pattern, type)
      @report.todo("The environment #{NAME} also lets the #{type} #{pattern} use it, which new_repo_setup.rb doesn't " \
                   "add, so it was left as it is. A job of any workflow that runs for such a #{type} and names the " \
                   "environment can read the App's private key: remove the rule in the repository's Settings, under " \
                   "Environments, #{NAME}, unless it should.", drift: true)
    end

    def guarded(step = STEP)
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{step}"
    end
  end
end
