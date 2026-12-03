# frozen_string_literal: true

require "yaml"
require_relative "config_error"
require_relative "../../../shared/lib/runbook/secret_source"

module ForumSetup
  # The forum: its URL, the user who made the API key, where to get the
  # key, and the pattern of a category's incoming address.
  SiteConfig = Data.define(:url, :api_user, :key_command, :key_file, :address_pattern) do
    def self.load(path)
      data = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless data.is_a?(Hash)

      new(**fields(data, path))
    rescue Errno::ENOENT
      raise ConfigError, "#{path}: no such file (copy forum.example.yml to forum.yml and edit it)"
    rescue Psych::Exception => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    def self.fields(data, path)
      key = key_source(data["api_key"], path)
      {
        url: required(data, "url", path).chomp("/"),
        api_user: required(data, "api_user", path),
        key_command: key.op_reference && ["op", "read", key.op_reference],
        key_file: key.file && File.expand_path(key.file),
        address_pattern: required(data, "address_pattern", path)
      }
    end

    def self.key_source(entry, path)
      Runbook::SecretSource.parse(entry, key: "api_key", file_example: "~/.config/forum/api-key")
    rescue Runbook::SecretSource::Invalid => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    def self.required(data, name, path)
      value = data[name]
      raise ConfigError, "#{path}: missing #{name}" unless value.is_a?(String) && !value.empty?

      value
    end

    # The incoming address of the category with this slug.
    def address_for(slug)
      format(address_pattern, slug: slug)
    rescue KeyError, ArgumentError
      raise ConfigError, "address_pattern must be a format string using %{slug}, such as replies+%{slug}@forum.example.com"
    end
  end
end
