# frozen_string_literal: true

require "shellwords"
require_relative "cutter_app"
require_relative "deploy_keys_setting"
require_relative "immutable_releases"
require_relative "interaction_limit"
require_relative "local_repository"
require_relative "package_repositories"
require_relative "pages_environment"
require_relative "pages_site"
require_relative "private_vulnerability_reporting"
require_relative "release_line"
require_relative "report"
require_relative "rubygems_environment"
require_relative "scripts"
require_relative "stable_branch"
require_relative "tag_rulesets"
require_relative "usage_error"

module RepoSetup
  # Brings one repository, on GitHub and on this computer, to the state setdef
  # keeps its repositories in. Safe to run again: it creates only what is
  # missing, and sends only the settings that differ.
  class RepositorySetup
    # The name of the trunk branch.
    TRUNK = LocalRepository::TRUNK
    # Each REST setting: what the report calls it, the verb that agrees with
    # that name, and the value setdef wants.
    REST_SETTINGS = { "has_wiki" => ["the wiki", "is", false], "has_projects" => ["Projects", "are", false],
                      "has_issues" => ["issues", "are", true] }.freeze
    # The pull requests setting, as one REST_SETTINGS entry, for a project that
    # takes its patches on the forum.
    PULL_REQUESTS = ["has_pull_requests", ["pull requests", "are", false]].freeze
    # What the run after the push does about a default branch that is another branch.
    DEFAULT_BRANCH_CHECK = "the run checks that #{TRUNK} is the default branch and sets it if not"
    # What happens to the default branch of a repository with no branch yet, which
    # GitHub names before the first push, and which is no problem then.
    EMPTY_REPOSITORY_CHECK = "GitHub makes the first branch pushed to an empty repository its default branch " \
                             "(https://docs.github.com/en/pull-requests/reference/branches#about-the-default-branch), " \
                             "and the run checks that it is #{TRUNK}"
    # The place in the web interface to change the default branch, as a `format` string
    # with the `branch`, for a person to follow when the call that does it fails.
    DEFAULT_BRANCH_STEP = "In the repository's Settings, under \"Default branch\", switch to %<branch>s."
    # The place in the web interface to limit who can open issues, as a `format` string
    # with `discussions` as "on" or "off", for a person to follow when the call that does it fails.
    ISSUE_CREATION_STEP = "In the repository's Settings, under Features, set Issues to " \
                          "\"Creation allowed by: Collaborators only\", and turn Discussions %<discussions>s."

    # `project` is a ProjectConfig: what the project's file declares decides
    # the settings. A project with a forum category takes its patches and
    # questions there, so pull requests and Discussions are off for it.
    # `roles` is a CollaboratorRoles. `forum` is a Forum, or nil when the
    # site config has no forum address; it is asked only to report.
    # `options` are the options a person gave, each path made absolute, which
    # every line that says to run the script again repeats. `cutter_app` is a
    # CutterApp for a project whose file says its workflows act as
    # setdef/Cutter's GitHub App, and nil for any other. `log` is where a run
    # that changes something says what the change lets people do. `write_keys`
    # is a WriteKeys, or nil for a run that says nothing about deploy keys.
    def initialize(project:, github:, runner:, path:, report:, roles:, forum: nil, options: [], cutter_app: nil,
                   write_keys: nil, log: $stderr)
      @project = project
      @rerun = Scripts.command(Scripts::NEW_REPO_SETUP, project.file, options)
      @name = project.repository
      @github = github
      @runner = runner
      @path = path
      @report = report
      @roles = roles
      @forum = forum
      @cutter_app = cutter_app
      @write_keys = write_keys
      @log = log
    end

    def call
      converge
      report_forum_category
      local_repository(@path).call
      @report
    end

    # The local folder at `path`. Its branch is checked only before 1.0.0.
    def local_repository(path)
      LocalRepository.new(runner: @runner, path: path, name: @name, report: @report,
                          branch_checked: release_line.default_branch == TRUNK)
    end

    # The repository's state on GitHub: creation, settings, default branch,
    # roles, what Cutter's GitHub App needs, the Pages site, the environment
    # `rubygems`, what a tap or bucket takes, and the deploy keys that may
    # write. The audit runs this alone, over a runner that
    # writes nothing.
    def converge
      repo = existing_or_created
      apply_rest_settings(repo)
      apply_graphql_settings(repo)
      reporting.call(repo)
      InteractionLimit.new(name: @name, visibility: @project.visibility, github: @github, report: @report).call(repo)
      ImmutableReleases.new(name: @name, github: @github, report: @report).call(repo)
      TagRulesets.new(name: @name, rerun: @rerun, github: @github, report: @report).call(repo)
      set_default_branch(repo)
      @roles.call(repo)
      @cutter_app&.call(repo)
      publish_pages(repo) if @project.pages
      RubygemsEnvironment.new(name: @name, github: @github, report: @report).call(repo) if @project.rubygems
      prepare_package_repositories(repo)
      @write_keys&.call(repo)
    end

    private

    # What a project needs when its releases go to a tap or a bucket.
    def prepare_package_repositories(repo)
      return if @project.package_repositories.empty?

      DeployKeysSetting.new(name: @name, github: @github, report: @report, log: @log).call(repo)
      PackageRepositories.new(name: @name, repositories: @project.package_repositories, github: @github,
                              report: @report).call
    end

    # A GitHub Pages site that a workflow builds, and the environment its
    # workflow deploys from.
    def publish_pages(repo)
      PagesSite.new(name: @name, github: @github, report: @report).call
      PagesEnvironment.new(name: @name, github: @github, report: @report).call(repo)
    end

    def reporting
      PrivateVulnerabilityReporting.new(name: @name, visibility: @project.visibility, github: @github,
                                        report: @report)
    end

    def existing_or_created
      repo = @github.repository(@name)
      return created if repo.nil?

      @report.unchanged("#{@name} exists on GitHub")
      note_visibility(repo)
      repo
    end

    def created
      check_creator
      @github.create_repository(@name, visibility: @project.visibility, description: @project.description)
      @report.changed("created #{@name} (#{@project.visibility})" \
                      "#{" with the description #{@project.description.inspect}" if @project.description}")
      @github.repository(@name) || {}
    end

    # Stops a run that would make an account the site file lists below admin
    # the repository's admin. A dry run creates nothing, so it goes ahead
    # and says where the real run would stop.
    def check_creator
      refusal = @roles.creator_refusal
      return unless refusal
      raise UsageError, refusal unless @report.dry_run?

      @report.todo("#{refusal} Without --dry-run, the script stops here, before it creates anything, and exits with 2.")
    end

    def note_visibility(repo)
      actual = repo["private"] ? "private" : "public"
      return if @project.visibility == actual

      @report.todo("Visibility is #{actual}, not #{@project.visibility} as the project file says; not changed. " \
                   "Change it in Settings, under Danger Zone, if you mean to.", drift: true)
    end

    def apply_rest_settings(repo)
      settings = rest_settings
      wanted = settings.transform_values(&:last)
      wanted["description"] = @project.description if @project.description && repo.key?("description")
      differing = wanted.reject { |key, value| repo[key] == value }
      settings.each { |key, (label, verb, value)| report_setting(label, verb, value, differing.key?(key)) }
      if differing.key?("description")
        @report.changed("set the description to #{@project.description.inspect} (was #{repo['description'].inspect})")
      end
      return if differing.empty?

      @github.update_repository(@name, differing)
    end

    def rest_settings
      return REST_SETTINGS.merge([PULL_REQUESTS].to_h) if @project.forum_slug

      @report.todo("Pull requests are left as they are, because the project file has no forum part. Add one " \
                   "when the project takes its patches on the forum.")
      REST_SETTINGS
    end

    def report_setting(label, verb, value, differs)
      state = value ? "on" : "off"
      differs ? @report.changed("turned #{label} #{state}") : @report.unchanged("#{label} #{verb} #{state}")
    end

    def apply_graphql_settings(repo)
      input = {}
      input[:issueCreationPolicy] = "COLLABORATORS_ONLY" unless issue_policy_set?(repo)
      input[:hasDiscussionsEnabled] = discussions_wanted unless repo["has_discussions"] == discussions_wanted
      @report.unchanged("only collaborators can open issues") unless input.key?(:issueCreationPolicy)
      @report.unchanged("Discussions are #{discussions_wanted ? 'on' : 'off'}") unless input.key?(:hasDiscussionsEnabled)
      return if input.empty?

      @github.update_settings(repo.fetch("node_id", "REPOSITORY_ID"), input)
      describe(input)
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: " \
                           "#{format(ISSUE_CREATION_STEP, discussions: discussions_wanted ? 'on' : 'off')}"
    end

    # Questions go to the forum when the project has a category there, and to
    # Discussions otherwise. Two places for them would split the answers.
    def discussions_wanted = @project.forum_slug.nil?

    def issue_policy_set?(repo)
      repo.key?("node_id") && @github.issue_creation_policy(@name) == "COLLABORATORS_ONLY"
    end

    def describe(input)
      @report.changed("limited who can open issues to collaborators") if input.key?(:issueCreationPolicy)
      @report.changed("turned Discussions #{input[:hasDiscussionsEnabled] ? 'on' : 'off'}") if input.key?(:hasDiscussionsEnabled)
    end

    # Asks the forum whether the declared category exists, to report it. The
    # answer changes no setting, and a forum that doesn't answer fails nothing.
    def report_forum_category
      slug = @project.forum_slug
      return unless slug
      return @report.todo("github.yml has no forum_url, so the forum category #{slug} was not checked.") unless @forum

      answer = @forum.category_answer(slug)
      return if answer == "200"

      @report.todo("#{forum_answer(slug, answer)} If the forum has no category #{slug} yet, run the forum setup: " \
                   "#{Scripts.command('forum/new_project_setup/new_project_setup.rb', @project.file)}")
    end

    # An HTTP status the forum gave, or why it gave none.
    def forum_answer(slug, answer)
      return "The forum answered #{answer}, not 200, for #{@forum.category_address(slug)}." if answer.match?(/\A\d{3}\z/)

      "The forum category #{slug} was not checked: #{answer}."
    end

    # The default branch follows the release line: trunk before 1.0.0, when the
    # latest work is what people use, and stable from 1.0.0 on, so the front
    # page shows the release people install. From 1.0.0 on the stable branch
    # is first brought to the newest release, and a stable branch that has
    # diverged from it is not made the default. A repository that has no trunk
    # branch is left as it is.
    def set_default_branch(repo)
      wanted = release_line.default_branch
      stable = stable_branch.call(default_branch: repo["default_branch"])
      return @report.unchanged("the default branch is #{wanted}") if repo["default_branch"] == wanted
      return if stable == :diverged

      present = wanted == ReleaseLine::STABLE ? stable == :ready : @github.branch?(@name, wanted)
      return @report.todo(push_step(repo["default_branch"]), drift: true) unless present

      change_default_branch(wanted)
      @report.changed("made #{wanted} the default branch")
    end

    def stable_branch
      StableBranch.new(name: @name, release_line: release_line, github: @github, report: @report)
    end

    def release_line
      @release_line ||= ReleaseLine.new(tags: @github.tags(@name))
    end

    # What to do before the default branch can change. A folder that has no
    # commit on trunk needs the first commit before the push, and the folder
    # may hold files that must not be public, so the step says to look first.
    def push_step(default_branch)
      check = default_branch_check(default_branch)
      return "Push #{TRUNK} (git push -u origin #{TRUNK}), then run #{@rerun} again; #{check}." if @path.nil? || commit_on_trunk?

      git = "git -C #{Shellwords.escape(@path)}"
      "Make the first commit, then push #{TRUNK}, then run #{@rerun} again; " \
        "#{check}. First check that #{git} status lists no file that mustn't be public. Then run: " \
        "#{git} add -A, #{git} commit -m \"chore: first commit\", #{git} push -u origin #{TRUNK}"
    end

    # A default branch that doesn't exist as a branch means the repository has
    # none yet, so the push of trunk makes it the default.
    def default_branch_check(default_branch)
      return EMPTY_REPOSITORY_CHECK unless default_branch && @github.branch?(@name, default_branch)

      "#{DEFAULT_BRANCH_CHECK} (it is #{default_branch} now)"
    end

    def commit_on_trunk?
      @runner.call(["git", "-C", @path, "rev-parse", "--verify", "--quiet", "refs/heads/#{TRUNK}"]).success?
    end

    def change_default_branch(branch)
      @github.update_repository(@name, { "default_branch" => branch })
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{format(DEFAULT_BRANCH_STEP, branch: branch)}"
    end
  end
end
