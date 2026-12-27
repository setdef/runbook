# frozen_string_literal: true

require_relative "command_failed"
require_relative "release_line"
require_relative "release_refs"
require_relative "restricted_environment"
require_relative "run_holds"

module RepoSetup
  # The environment that holds the private key of setdef/Cutter's GitHub App,
  # which only the jobs that name it can read. Cutter's release job names it
  # in every run, for trunk, a release branch, or a version tag, so it must
  # hold no run: no required reviewer and no wait timer. Its deployment rules
  # let exactly those refs use it, since GitHub matches each rule against the
  # ref of the run. The rules come from ReleaseRefs, as the tag rulesets'
  # patterns do.
  #
  # A RestrictedEnvironment sets it up. It stores the App's private key as the
  # environment's secret only when the environment lacks the secret, and never
  # replaces one: GitHub never gives a secret's value back, so the script can't
  # tell an old key from the right one.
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
    # What a deployment rule the setup doesn't add lets happen, as
    # DeploymentRules takes it.
    RISK = "A job of any workflow that runs for such a %<type>s and names the environment can read the App's " \
           "private key"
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
      @environment = RestrictedEnvironment.new(name: name, environment: NAME, rules: RULES, risk: RISK, step: STEP,
                                               holds: RunHolds::Removed, github: github, report: report)
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no environment.
    def call(repo)
      @environment.call(repo)
      store_key(!repo.empty? && @github.environment_secret?(@name, NAME, KEY_SECRET))
    end

    private

    def store_key(stored)
      return @report.unchanged("the environment #{NAME} has the secret #{KEY_SECRET}") if stored

      guarded { @github.set_environment_secret(@name, NAME, KEY_SECRET, @key) } if @key
      @report.changed("stored the App's private key from #{@key || 'app_key in github.yml'} as the secret " \
                      "#{KEY_SECRET} of the environment #{NAME}")
    end

    def guarded
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{KEY_STEP}"
    end
  end
end
