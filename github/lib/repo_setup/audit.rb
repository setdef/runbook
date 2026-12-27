# frozen_string_literal: true

require_relative "collaborator_roles"
require_relative "cutter_app"
require_relative "github"
require_relative "release_keys"
require_relative "report"
require_relative "repository_setup"
require_relative "write_keys"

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
    # run the new-repository script again repeats. `config_file` is the path
    # of the site file that `config` came from, which a message about it names.
    def initialize(projects:, config:, config_file:, runner:, home:, gh: ["gh"], options: [])
      @options = options
      @config_file = config_file
      @projects = projects
      @config = config
      @runner = runner
      @home = home
      @gh = gh
      @release_keys = ReleaseKeys.new(projects)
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
                                  roles: roles, options: @options, cutter_app: cutter_app(project, github, report),
                                  write_keys: write_keys(project, github, report))
      setup.converge
      local_folder(project, setup, report)
      [report.differences, report.reminders]
    end

    # The settings Cutter's GitHub App needs, for a project whose file asks
    # for them, and nil for any other.
    def cutter_app(project, github, report)
      return unless project.cutter_app

      CutterApp.new(name: project.repository, app_id: @config.cutter_app_id(@config_file, project.file),
                    github: github, report: report)
    end

    # The audit checks the deploy keys of every repository it reads.
    def write_keys(project, github, report)
      WriteKeys.new(name: project.repository, release_keys: @release_keys, github: github, report: report)
    end

    def local_folder(project, setup, report)
      path = @config.local_folder(project.repository, home: @home)
      return report.note("not checked: no local folder in github.yml") unless path

      setup.local_repository(path).check_branch
    end
  end
end
