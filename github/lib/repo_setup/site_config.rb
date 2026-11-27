# frozen_string_literal: true

require "yaml"
require_relative "config_error"

module RepoSetup
  # What differs from one site to another: the people and automation
  # accounts that collaborate on every repository, with the role each has
  # (`collaborators`, a mapping of account name to role), and the address of
  # the forum (`forum_url`, optional, needed only for --forum-category).
  # A role is one of GitHub's repository roles.
  SiteConfig = Data.define(:forum_url, :collaborators) do
    ROLES = %w[pull triage push maintain admin].freeze

    def self.load(path)
      data = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless data.is_a?(Hash)

      new(forum_url: forum_url(data, path), collaborators: collaborators(data, path))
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

    def self.collaborators(data, path)
      people = data["collaborators"]
      raise ConfigError, "#{path}: collaborators must be a mapping of account name to role" unless people.is_a?(Hash)

      people.each do |login, role|
        next if ROLES.include?(role)

        raise ConfigError, "#{path}: the role of #{login} is #{role.inspect}, not one of #{ROLES.join(', ')}"
      end
    end
  end
end
