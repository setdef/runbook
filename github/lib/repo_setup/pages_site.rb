# frozen_string_literal: true

require_relative "command_failed"

module RepoSetup
  # Keeps a repository's GitHub Pages site built by a GitHub Actions workflow,
  # which GitHub's REST API calls the build type "workflow". It creates the
  # site when the repository has none, and switches a site that GitHub builds
  # from a branch (build type "legacy"). It leaves a site that is right alone,
  # and changes nothing else about the site.
  class PagesSite
    # The place in the web interface to choose the workflow build, for a person to follow
    # when the call that does it fails.
    STEP = "In the repository's Settings, under Pages, set Source to \"GitHub Actions\"."
    # The build type of a site that a GitHub Actions workflow builds.
    WORKFLOW = "workflow"

    def initialize(name:, github:, report:)
      @name = name
      @github = github
      @report = report
    end

    def call
      site = @github.pages_site(@name)
      return create if site.nil?
      return @report.unchanged("GitHub Pages is built by a GitHub Actions workflow") if site["build_type"] == WORKFLOW

      switch(site)
    end

    private

    def create
      guarded { @github.create_pages_site(@name) }
      @report.changed("created the GitHub Pages site, built by a GitHub Actions workflow")
    end

    def switch(site)
      guarded { @github.update_pages_build_type(@name) }
      @report.changed("switched the GitHub Pages site to a GitHub Actions workflow " \
                      "(was #{site['build_type'] || 'unset'}, from the branch #{site.dig('source', 'branch')})")
    end

    def guarded
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{STEP}"
    end
  end
end
