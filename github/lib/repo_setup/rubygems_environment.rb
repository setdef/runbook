# frozen_string_literal: true

require_relative "release_line"
require_relative "release_refs"
require_relative "restricted_environment"
require_relative "run_holds"

module RepoSetup
  # The environment `rubygems`, which limits the runs that can ask RubyGems.org
  # for a key to push the project's gems, once the job that calls
  # setdef/Cutter's rubygems.yml is in it. Cutter's guide, "Let only some runs
  # push", has that job run for trunk, a release branch, or a version tag, and
  # says to hold it with no required reviewer and no wait timer
  # (https://github.com/setdef/Cutter/blob/trunk/docs/how-to/push-gems.md).
  #
  # A RestrictedEnvironment sets it up. It has no secret: RubyGems.org trusts
  # the job by what GitHub says about its run.
  class RubygemsEnvironment
    # The environment's name, which Cutter's guide has the calling workflow
    # pass to Cutter as `environment`.
    NAME = "rubygems"
    # The deployment rules, each a name pattern and the type of ref it matches.
    RULES = [[ReleaseLine::TRUNK, "branch"], [ReleaseRefs::RELEASE_BRANCH, "branch"],
             [ReleaseRefs::VERSION_TAG, "tag"]].freeze
    # What a deployment rule the setup doesn't add lets happen, as
    # DeploymentRules takes it.
    RISK = "A job that runs for such a %<type>s can push the project's gems to RubyGems.org"
    # The place in the web interface to set the environment up, for a person to follow when a
    # call that does it fails.
    STEP = "In the repository's Settings, under Environments, open #{NAME} (click New environment to create it), " \
           "clear Required reviewers and Wait timer, choose \"Selected branches and tags\" under Deployment branches " \
           "and tags, and add the branch rules #{ReleaseLine::TRUNK} and #{ReleaseRefs::RELEASE_BRANCH} and the tag " \
           "rule #{ReleaseRefs::VERSION_TAG}.".freeze

    def initialize(name:, github:, report:)
      @environment = RestrictedEnvironment.new(name: name, environment: NAME, rules: RULES, risk: RISK, step: STEP,
                                               holds: RunHolds::Removed, github: github, report: report)
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no environment.
    def call(repo) = @environment.call(repo)
  end
end
