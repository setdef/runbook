# frozen_string_literal: true

require_relative "app_installation"
require_relative "command_failed"
require_relative "release_environment"

module RepoSetup
  # What a repository whose workflows act as setdef/Cutter's GitHub App
  # needs from its settings, in the names Cutter's release reference gives
  # them ("A GitHub App"). The App's ID is a repository variable, since a
  # called workflow's `with:` can read `vars` but not `secrets`, and the
  # environment that holds the App's private key is a ReleaseEnvironment, and
  # the App's installation on the repository is an AppInstallation.
  # Sets each setting that differs, and leaves alone each one that is right.
  class CutterApp
    # The repository variable that holds the App's ID.
    ID_VARIABLE = "RELEASE_APP_ID"
    # The place in the web interface to set the variable, as a `format` string with the `id`,
    # for a person to follow when the call that does it fails.
    ID_STEP = "In the repository's Settings, under Secrets and variables, Actions, Variables, set the repository " \
              "variable #{ID_VARIABLE} to %<id>s."

    # `app_id` is the App's ID, from the site file. `key` is where its
    # private key is, an AppKey place, or nil for the audit, which reads no key.
    def initialize(name:, app_id:, github:, report:, key: nil)
      @name = name
      @app_id = app_id
      @key = key
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no settings yet.
    def call(repo)
      set_id(repo.empty? ? nil : @github.variable(@name, ID_VARIABLE))
      ReleaseEnvironment.new(name: @name, github: @github, report: @report, key: @key).call(repo)
      AppInstallation.new(name: @name, app_id: @app_id, github: @github, report: @report).call(repo)
    end

    private

    def set_id(current)
      id = @app_id.to_s
      return @report.unchanged("the repository variable #{ID_VARIABLE} is #{id}") if current == id

      guarded(format(ID_STEP, id: id)) do
        current ? @github.update_variable(@name, ID_VARIABLE, id) : @github.create_variable(@name, ID_VARIABLE, id)
      end
      @report.changed("set the repository variable #{ID_VARIABLE} to #{id}#{" (was #{current})" if current}")
    end

    def guarded(step)
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{step}"
    end
  end
end
