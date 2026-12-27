# frozen_string_literal: true

require "yaml"
require_relative "config_error"
require_relative "package_repository"
require_relative "repository_name"
require_relative "usage_error"

module RepoSetup
  # What a project's file declares for its repository: the `github:` part
  # (`repository`, `visibility`, an optional `description`, `cutter_app`,
  # true when the project's workflows act as setdef/Cutter's GitHub App and
  # false when the file leaves it out, `pages`, "actions" when the project
  # publishes a GitHub Pages site that a GitHub Actions workflow builds and
  # nil when the file leaves it out, and `rubygems`, true when the project
  # publishes gems with setdef/Cutter and false when the file leaves it out,
  # and `homebrew` and `scoop`, each true when the project publishes that way
  # with Cutter and false when the file leaves it out), and, when
  # the project has a category on the forum, that category's slug from the
  # `forum:` part. Other runbooks read the rest of the file. The settings
  # follow from what the file declares, never from what exists now. `file` is
  # the file's absolute path, for the commands that name it.
  ProjectConfig = Data.define(:repository, :visibility, :description, :cutter_app, :pages, :rubygems, :homebrew, :scoop,
                               :forum_slug, :file) do
    # The values a project's `visibility` may have.
    VISIBILITIES = %w[public private].freeze

    def self.load(path)
      file = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless file.is_a?(Hash)

      github = part(file, "github", path, required: true)
      new(repository: repository(github, path), visibility: visibility(github, path),
          description: github["description"], cutter_app: flag(github, "cutter_app", path),
          pages: pages(github, path), rubygems: flag(github, "rubygems", path),
          homebrew: flag(github, "homebrew", path), scoop: flag(github, "scoop", path),
          forum_slug: forum_slug(file, path), file: File.expand_path(path))
    rescue Errno::ENOENT
      raise ConfigError, "#{path}: no such file"
    rescue Psych::Exception => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    # The tap and the bucket that the project's releases go to, as the file declares.
    def package_repositories
      [(PackageRepository::HOMEBREW if homebrew), (PackageRepository::SCOOP if scoop)].compact
    end

    # Whether the project's releases go to the repository `other`, a tap or a
    # bucket of the project's owner. GitHub ignores letter case in names.
    def publishes_to?(other)
      package_repositories.any? { |package| other.to_s.casecmp?("#{repository.owner}/#{package.repository}") }
    end

    def self.part(file, name, path, required:)
      value = file[name]
      return value if value.is_a?(Hash)
      return nil unless required

      raise ConfigError, "#{path}: missing the #{name} part, a mapping"
    end

    def self.repository(github, path)
      RepositoryName.parse(github["repository"])
    rescue UsageError => error
      raise ConfigError, "#{path}: github.repository: #{error.message}"
    end

    def self.visibility(github, path)
      return github["visibility"] if VISIBILITIES.include?(github["visibility"])

      raise ConfigError, "#{path}: github.visibility must be public or private"
    end

    # A key of the github part that is true or false, and false when left out.
    def self.flag(github, key, path)
      value = github.fetch(key, false)
      return value if [true, false].include?(value)

      raise ConfigError, "#{path}: github.#{key} must be true or false"
    end

    def self.pages(github, path)
      value = github["pages"]
      return value if [nil, "actions"].include?(value)

      raise ConfigError, "#{path}: github.pages must be actions"
    end

    def self.forum_slug(file, path)
      forum = part(file, "forum", path, required: false)
      return nil unless forum

      slug = forum["slug"]
      return slug if slug.is_a?(String) && !slug.empty?

      raise ConfigError, "#{path}: missing forum.slug"
    end
  end
end
