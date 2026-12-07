# frozen_string_literal: true

require "yaml"
require_relative "../../../shared/lib/runbook/secret_source"
require_relative "config_error"
require_relative "op_reference"
require_relative "repository_name"
require_relative "usage_error"

module RepoSetup
  # What differs from one site to another: the people and automation
  # accounts that collaborate on every repository, with the role each has
  # (`collaborators`, a mapping of account name to role), and the address of
  # the forum (`forum_url`, optional, asked about a project's category only
  # to report), and
  # where this computer keeps its clones: `local_folders`, a mapping of
  # repository (ORG/NAME) to path, and `local_root`, optional, a folder that
  # holds ORG/NAME for each repository the mapping does not list.
  # A role is one of GitHub's repository roles. A path starts with "/" or "~/",
  # and, where `windows` is true, may start with a drive letter, a colon, and
  # a slash or a backslash, as in C:/Users/you/code. Off Windows, "C:/code" is
  # a relative path, so it is refused. A network share is written with
  # slashes, "//server/share/code", which starts with "/"; the form with
  # backslashes, \\server\share, is refused, so a share has one spelling.
  # `app_key`, optional, is the entry that says where register_app.rb saves a
  # GitHub App's private key, as the file writes it: `load` leaves it
  # unchecked, and only a script that needs the key reads it, through
  # `key_source`, so a mistake in it stops no other script. `app_id`,
  # optional, is that App's ID, a whole number above 0, or nil.
  SiteConfig = Data.define(:forum_url, :collaborators, :local_folders, :local_root, :app_key, :app_id) do
    # The roles GitHub gives a collaborator on a repository.
    ROLES = %w[pull triage push maintain admin].freeze

    # What a folder may start with, off Windows and on it.
    FOLDER_START = %r{\A(/|~/)}
    WINDOWS_FOLDER_START = %r{\A(/|~/|[A-Za-z]:[/\\])}

    def self.load(path, windows: false)
      data = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless data.is_a?(Hash)

      new(forum_url: forum_url(data, path), collaborators: collaborators(data, path),
          local_folders: local_folders(data, path, windows),
          local_root: local_path(data["local_root"], "local_root", path, windows),
          app_key: data["app_key"], app_id: app_id(data, path))
    rescue Errno::ENOENT
      raise ConfigError, "#{path}: no such file (copy github.example.yml to github.yml and edit it)"
    rescue Psych::Exception => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    def self.forum_url(data, path)
      url = data["forum_url"]
      return nil if url.nil?
      raise ConfigError, "#{path}: forum_url must be an address such as https://forum.example.com" unless url.is_a?(String)

      url.chomp("/")
    end

    def self.app_id(data, path)
      id = data["app_id"]
      return id if id.nil? || (id.is_a?(Integer) && id.positive?)

      raise ConfigError, "#{path}: app_id must be the GitHub App's ID, a whole number such as 123456, without quotes"
    end

    def self.local_folders(data, path, windows)
      folders = data.fetch("local_folders", {})
      raise ConfigError, "#{path}: local_folders must be a mapping of repository (ORG/NAME) to a folder" unless folders.is_a?(Hash)

      folders.to_h do |repository, folder|
        [RepositoryName.parse(repository).to_s.downcase, local_path(folder, "local_folders: #{repository}", path, windows)]
      rescue UsageError => error
        raise ConfigError, "#{path}: local_folders: #{error.message}"
      end
    end

    def self.local_path(folder, what, path, windows)
      return nil if folder.nil?
      return folder if folder.is_a?(String) && folder.match?(windows ? WINDOWS_FOLDER_START : FOLDER_START)

      forms = windows ? "/, ~/, or a drive letter, a colon, and / or \\, such as C:/" : "/ or ~/"
      raise ConfigError, "#{path}: #{what} must be a folder that starts with #{forms}"
    end

    def self.collaborators(data, path)
      people = data["collaborators"]
      raise ConfigError, "#{path}: collaborators must be a mapping of account name to role" unless people.is_a?(Hash)

      people.each do |login, role|
        next if ROLES.include?(role)

        raise ConfigError, "#{path}: the role of #{login} is #{role.inspect}, not one of #{ROLES.join(', ')}"
      end
    end

    # Where register_app.rb saves a GitHub App's private key: the
    # Runbook::SecretSource that `app_key` names, or nil when the site file
    # has no `app_key`. Its `op_reference`, when it has one, is the OpReference
    # of a 1Password secret reference to a field outside any section, already
    # checked, so a caller never parses the text again. Raises ConfigError,
    # naming `path`, the site file, when `app_key` is malformed.
    def key_source(path)
      return nil if app_key.nil?

      source = Runbook::SecretSource.parse(app_key, key: "app_key", file_example: "~/keys/cutter-for-setdef.pem")
      source.op_reference ? source.with(op_reference: OpReference.parse(source.op_reference)) : source
    rescue Runbook::SecretSource::Invalid, OpReference::Invalid => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    # The ID of the GitHub App that a project file's `cutter_app: true` asks
    # for. Raises ConfigError, naming `path`, the site file, and
    # `project_file`, when the site file has no `app_id`.
    def cutter_app_id(path, project_file)
      return app_id if app_id

      raise ConfigError, "#{path} has no app_id, the ID of setdef/Cutter's GitHub App, which #{project_file} asks for " \
                         "with cutter_app: true: add app_id beside app_key, as github.example.yml shows"
    end

    # Where the private key of the GitHub App that a project file's
    # `cutter_app: true` asks for is: the Runbook::SecretSource that
    # `key_source` gives. Raises ConfigError, naming `path`, the site file,
    # and `project_file`, when the site file has no `app_key` or a malformed one.
    def cutter_app_key(path, project_file)
      key_source(path) ||
        raise(ConfigError, "#{path} has no app_key, the place of the private key of setdef/Cutter's GitHub App, which " \
                           "#{project_file} asks for with cutter_app: true: add app_key, as github.example.yml shows")
    end

    # The folder this computer keeps `name` in: the one `local_folders` lists
    # (GitHub ignores case in a name, so this does too), else ORG/NAME under
    # `local_root`, else nil. `home` stands for a leading "~".
    def local_folder(name, home:)
      folder = local_folders[name.to_s.downcase] || (File.join(local_root, name.owner, name.name) if local_root)
      folder && (folder.start_with?("~/") ? File.join(home, folder.delete_prefix("~/")) : folder)
    end
  end
end
