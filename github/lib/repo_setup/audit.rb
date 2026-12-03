# frozen_string_literal: true

require_relative "collaborator_roles"
require_relative "github"
require_relative "report"
require_relative "repository_setup"

module RepoSetup
  # Compares each project's repository with the state RepositorySetup brings
  # it to, and reports the differences. `runner` is wrapped by the caller so
  # that it cannot change anything: the audit is that comparison with no
  # writes. It reads the branch of each project's local folder that `config`
  # lists and that exists, and never changes it. It never asks the forum. It
  # asks who `gh` is signed in as only to leave that account out of the
  # collaborators it reports, and it refuses no account.
  class Audit
    # What an audit found: the `lines` to print, and whether anything `drifted`.
    Result = Data.define(:lines, :drifted)

    # `options` are the options a person gave, which every line that says to
    # run the new-repository script again repeats.
    def initialize(projects:, config:, runner:, home:, gh: ["gh"], options: [])
      @options = options
      @projects = projects
      @config = config
      @runner = runner
      @home = home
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
      roles = CollaboratorRoles.new(name: project.repository, github: github, wanted: @config.collaborators, report: report)
      setup = RepositorySetup.new(project: project, github: github, runner: @runner, path: nil, report: report,
                                  roles: roles, options: @options)
      setup.converge
      local_folder(project, setup, report)
      [report.differences, report.reminders]
    end

    def local_folder(project, setup, report)
      path = @config.local_folder(project.repository, home: @home)
      return report.note("not checked: no local folder in github.yml") unless path

      setup.local_repository(path).check_branch
    end
  end
end
