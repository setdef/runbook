# frozen_string_literal: true

require_relative "local_repository"
require_relative "report"
require_relative "usage_error"

module RepoSetup
  # Brings one repository, on GitHub and on this computer, to the state setdef
  # keeps its repositories in. Safe to run again: it creates only what is
  # missing, and sends only the settings that differ.
  class RepositorySetup
    TRUNK = LocalRepository::TRUNK
    REST_SETTINGS = { "has_wiki" => ["the wiki", false], "has_projects" => ["Projects", false] }.freeze
    PULL_REQUESTS = ["has_pull_requests", ["pull requests", false]].freeze
    DEFAULT_BRANCH_STEP = "In the repository's Settings, under \"Default branch\", switch to trunk."
    ISSUE_CREATION_STEP = "In the repository's Settings, under Features, tick Issues, then choose " \
                          "\"Creation allowed by: Collaborators only\"."

    # `project` is a ProjectConfig: what the project's file declares decides
    # the settings. A project with a forum category takes its patches and
    # questions there, so pull requests and Discussions are off for it.
    # `roles` is a CollaboratorRoles. `forum` is a Forum, or nil when the
    # site config has no forum address; it is asked only to report.
    # `project_file` is the file's name, for the messages.
    def initialize(project:, github:, runner:, path:, report:, roles:, forum: nil, project_file: nil)
      @project = project
      @name = project.repository
      @github = github
      @runner = runner
      @path = path
      @report = report
      @roles = roles
      @forum = forum
      @project_file = project_file
    end

    def call
      @roles.check_signed_in_account
      converge
      report_forum_category
      LocalRepository.new(runner: @runner, path: @path, url: @name.https_url, report: @report).call
      @report
    end

    # The repository's state on GitHub: creation, settings, default branch, and
    # roles. The audit runs this alone, over a runner that writes nothing.
    def converge
      repo = existing_or_created
      apply_rest_settings(repo)
      apply_graphql_settings(repo)
      set_default_branch(repo)
      @roles.call
    end

    private

    def existing_or_created
      repo = @github.repository(@name)
      return created if repo.nil?

      @report.unchanged("#{@name} exists on GitHub")
      note_visibility(repo)
      repo
    end

    def created
      @github.create_repository(@name, visibility: @project.visibility, description: @project.description)
      @report.changed("created #{@name} (#{@project.visibility})" \
                      "#{" with the description #{@project.description.inspect}" if @project.description}")
      @github.repository(@name) || {}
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
      settings.each { |key, (label, value)| report_setting(label, value, differing.key?(key)) }
      return if differing.empty?

      @github.update_repository(@name, differing)
    end

    def rest_settings
      return REST_SETTINGS.merge([PULL_REQUESTS].to_h) if @project.forum_slug

      @report.todo("Pull requests are left as they are, because the project file has no forum part. Add one " \
                   "when the project has a category on the forum, which takes its patches.")
      REST_SETTINGS
    end

    def report_setting(label, value, differs)
      state = value ? "on" : "off"
      differs ? @report.changed("turned #{label} #{state}") : @report.unchanged("#{label} is #{state}")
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
      raise CommandFailed, "#{error.message}\nDo this by hand: #{ISSUE_CREATION_STEP}"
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

      @report.todo("The forum has no category #{slug} yet (#{@forum.category_address(slug)} answered #{answer}). " \
                   "Run the forum setup: ruby forum/new_project_setup/new_project_setup.rb #{@project_file}")
    end

    def set_default_branch(repo)
      return @report.unchanged("the default branch is #{TRUNK}") if repo["default_branch"] == TRUNK

      if @github.branch?(@name, TRUNK)
        change_default_branch
        @report.changed("made #{TRUNK} the default branch")
      else
        @report.todo("Push #{TRUNK} (git push -u origin #{TRUNK}), then run this script again to make it " \
                     "the default branch#{" instead of #{repo['default_branch']}" if repo['default_branch']}.", drift: true)
      end
    end

    def change_default_branch
      @github.update_repository(@name, { "default_branch" => TRUNK })
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{DEFAULT_BRANCH_STEP}"
    end
  end
end
