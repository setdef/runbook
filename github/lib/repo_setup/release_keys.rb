# frozen_string_literal: true

require_relative "package_repository"
require_relative "repository_name"

module RepoSetup
  # Which deploy keys that may write are accounted for: the ones
  # `cutter connect` makes, on the tap or the bucket that a project's file
  # says the project publishes to.
  class ReleaseKeys
    # The title `cutter connect homebrew` and `cutter connect scoop` give a
    # key, with the project's ORG/NAME captured
    # (https://github.com/setdef/Cutter/blob/trunk/docs/reference/cli.md#homebrew).
    TITLE = %r{\ACutter, for the releases of (#{PART}/#{PART})\z}o

    # `projects` are the ProjectConfig values of the project files a run was given.
    def initialize(projects)
      @projects = projects
    end

    # The ORG/NAME of the project that `title` says a key is for, when the key
    # is on a tap or a bucket, and nil otherwise.
    def publisher(repository, title)
      title[TITLE, 1] if PackageRepository::ALL.any? { |package| package.repository.casecmp?(repository.name) }
    end

    # Whether a key titled `title` may write to `repository`: :accounted,
    # :unaccounted, or :unknown when no file of its publisher was given.
    def standing(repository, title)
      publisher = publisher(repository, title)
      return :unaccounted unless publisher

      given = @projects.select { |project| project.repository.to_s.casecmp?(publisher) }
      return :unknown if given.empty?

      given.any? { |project| project.publishes_to?(repository) } ? :accounted : :unaccounted
    end
  end
end
