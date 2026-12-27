# frozen_string_literal: true

require_relative "release_line"
require_relative "release_refs"
require_relative "restricted_environment"
require_relative "run_holds"

module RepoSetup
  # The environment `github-pages`, which a workflow's job names to deploy a
  # GitHub Pages site, and which GitHub's Pages workflows use by default. Its
  # deployment rules let trunk deploy, and every version tag, since a project
  # may publish its site from the run that releases a version. The tag rule's
  # pattern is the tag rulesets' and the release environment's, from
  # ReleaseRefs.
  #
  # A RestrictedEnvironment sets it up, and leaves any required reviewer and
  # wait timer as they are.
  class PagesEnvironment
    # The environment's name, which GitHub's Pages workflow templates and
    # actions/deploy-pages use by default.
    NAME = "github-pages"
    # The deployment rules, each a name pattern and the type of ref it matches.
    RULES = [[ReleaseLine::TRUNK, "branch"], [ReleaseRefs::VERSION_TAG, "tag"]].freeze
    # What a deployment rule the setup doesn't add lets happen, as
    # DeploymentRules takes it.
    RISK = "A job that runs for such a %<type>s can publish the Pages site"
    # The place in the web interface to set the environment up, for a person to follow when a
    # call that does it fails.
    STEP = "In the repository's Settings, under Environments, open #{NAME} (click New environment to create it), " \
           "choose \"Selected branches and tags\" under Deployment branches and tags, and add the branch rule " \
           "#{ReleaseLine::TRUNK} and the tag rule #{ReleaseRefs::VERSION_TAG}.".freeze

    def initialize(name:, github:, report:)
      @environment = RestrictedEnvironment.new(name: name, environment: NAME, rules: RULES, risk: RISK, step: STEP,
                                               holds: RunHolds::Kept, github: github, report: report)
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no environment.
    def call(repo) = @environment.call(repo)
  end
end
