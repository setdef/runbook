# frozen_string_literal: true

require_relative "collaborator_roles"
require_relative "github"
require_relative "report"
require_relative "repository_setup"

module RepoSetup
  # Compares each project's repository with the state RepositorySetup brings
  # it to, and reports the differences. `runner` is wrapped by the caller so
  # that it cannot change anything: the audit is that comparison with no
  # writes. It never touches a local folder, the forum, or who `gh` is
  # signed in as.
  class Audit
    Result = Data.define(:lines, :drifted)

    def initialize(projects:, wanted_collaborators:, runner:, gh: ["gh"])
      @projects = projects
      @wanted = wanted_collaborators
      @runner = runner
      @gh = gh
    end

    # A Result: the lines to print, and whether any repository has drifted.
    def call
      results = @projects.map { |project| audit(project) }
      Result.new(lines: results.flat_map(&:first), drifted: results.any?(&:last))
    end

    private

    def audit(project)
      name = project.repository
      github = Github.new(runner: @runner, gh: @gh)
      return [["#{name} does not exist on GitHub"], true] if github.repository(name).nil?

      differences, reminders = differences(project, github)
      lines = differences.empty? ? ["#{name}: nothing has drifted."] : [name.to_s, *differences.map { |line| "  #{line}" }]
      [lines + reminders.map { |line| "  #{line}" }, !differences.empty?]
    end

    # The lines that are differences, and the reminders that are not.
    def differences(project, github)
      report = Report.new(dry_run: true)
      roles = CollaboratorRoles.new(name: project.repository, github: github, wanted: @wanted, report: report)
      RepositorySetup.new(project: project, github: github, runner: @runner, path: nil, report: report,
                          roles: roles).converge
      [report.differences, report.reminders]
    end
  end
end
