# frozen_string_literal: true

require_relative "local_repository"
require_relative "report"
require_relative "usage_error"

module RepoSetup
  # Brings one repository, on GitHub and on this computer, to the state setdef
  # keeps its repositories in. Safe to run again: it creates only what is
  # missing, and sends only the settings that differ.
  class RepositorySetup
    TRUNK = "trunk"
    REST_SETTINGS = { "has_wiki" => ["the wiki", false], "has_projects" => ["Projects", false],
                      "has_pull_requests" => ["pull requests", false] }.freeze
    DEFAULT_BRANCH_STEP = "In the repository's Settings, under \"Default branch\", switch to trunk."
    ISSUE_CREATION_STEP = "In the repository's Settings, under Features, tick Issues, then choose " \
                          "\"Creation allowed by: Collaborators only\"."

    def initialize(name:, github:, runner:, path:, report:, visibility: nil, description: nil, discussions: nil)
      @name = name
      @github = github
      @runner = runner
      @path = path
      @report = report
      @visibility = visibility
      @description = description
      @discussions = discussions
    end

    def call
      repo = existing_or_created
      apply_rest_settings(repo)
      apply_graphql_settings(repo)
      set_default_branch(repo)
      LocalRepository.new(runner: @runner, path: @path, url: @name.https_url, report: @report).call
      @report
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
      raise UsageError, "#{@name} does not exist yet: give --public or --private to create it" unless @visibility

      @github.create_repository(@name, visibility: @visibility, description: @description)
      @report.changed("created #{@name} (#{@visibility})#{" with the description #{@description.inspect}" if @description}")
      @github.repository(@name) || {}
    end

    def note_visibility(repo)
      actual = repo["private"] ? "private" : "public"
      return if @visibility.nil? || @visibility == actual

      @report.todo("Visibility is #{actual}, not #{@visibility} as asked; not changed. " \
                   "Change it in Settings, under Danger Zone, if you mean to.")
    end

    def apply_rest_settings(repo)
      wanted = REST_SETTINGS.transform_values(&:last)
      wanted["description"] = @description if @description && repo.key?("description")
      differing = wanted.reject { |key, value| repo[key] == value }
      REST_SETTINGS.each { |key, (label, value)| report_setting(label, value, differing.key?(key)) }
      return if differing.empty?

      @github.update_repository(@name, differing)
    end

    def report_setting(label, value, differs)
      state = value ? "on" : "off"
      differs ? @report.changed("turned #{label} #{state}") : @report.unchanged("#{label} is #{state}")
    end

    def apply_graphql_settings(repo)
      input = {}
      input[:issueCreationPolicy] = "COLLABORATORS_ONLY" unless issue_policy_set?(repo)
      input[:hasDiscussionsEnabled] = @discussions unless @discussions.nil? || repo["has_discussions"] == @discussions
      return @report.unchanged("only collaborators can open issues") if input.empty?

      @github.update_settings(repo.fetch("node_id", "REPOSITORY_ID"), input)
      describe(input)
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{ISSUE_CREATION_STEP}"
    end

    def issue_policy_set?(repo)
      repo.key?("node_id") && @github.issue_creation_policy(@name) == "COLLABORATORS_ONLY"
    end

    def describe(input)
      @report.changed("limited who can open issues to collaborators") if input.key?(:issueCreationPolicy)
      @report.changed("turned Discussions #{input[:hasDiscussionsEnabled] ? 'on' : 'off'}") if input.key?(:hasDiscussionsEnabled)
    end

    def set_default_branch(repo)
      return @report.unchanged("the default branch is #{TRUNK}") if repo["default_branch"] == TRUNK

      if @github.branch?(@name, TRUNK)
        change_default_branch
        @report.changed("made #{TRUNK} the default branch")
      else
        @report.todo("Push #{TRUNK} (git push -u origin #{TRUNK}), then run this script again to make it " \
                     "the default branch#{" instead of #{repo['default_branch']}" if repo['default_branch']}.")
      end
    end

    def change_default_branch
      @github.update_repository(@name, { "default_branch" => TRUNK })
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{DEFAULT_BRANCH_STEP}"
    end
  end
end
