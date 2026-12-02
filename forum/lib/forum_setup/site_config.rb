# frozen_string_literal: true

require "yaml"
require_relative "config_error"

module ForumSetup
  # What a 1Password secret reference starts with.
  OP_PREFIX = "op://"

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
      key = data["api_key"]
      raise ConfigError, "#{path}: api_key must have op_reference or file" unless key.is_a?(Hash)

      reference = op_reference(key["op_reference"], path)
      {
        url: required(data, "url", path).chomp("/"),
        api_user: required(data, "api_user", path),
        key_command: reference ? ["op", "read", reference] : nil,
        key_file: key_file(key["file"], path),
        address_pattern: required(data, "address_pattern", path)
      }.tap { |f| exactly_one_key_source!(f, path) }
    end

    def self.required(data, name, path)
      value = data[name]
      raise ConfigError, "#{path}: missing #{name}" unless value.is_a?(String) && !value.empty?

      value
    end

    def self.op_reference(reference, path)
      return reference if reference.nil? || (reference.is_a?(String) && reference.start_with?(OP_PREFIX))

      raise ConfigError, "#{path}: op_reference must be a secret reference such as op://VAULT/ITEM/FIELD"
    end

    def self.key_file(file, path)
      return if file.nil?
      raise ConfigError, "#{path}: file must be a path such as ~/.config/forum/api-key" unless file.is_a?(String) && !file.empty?

      File.expand_path(file)
    end

    def self.exactly_one_key_source!(fields, path)
      return if fields[:key_command].nil? ^ fields[:key_file].nil?

      raise ConfigError, "#{path}: under api_key, give op_reference or file, not both. An environment variable is not a " \
                         "source, since every child process inherits it."
    end

    # The incoming address of the category with this slug.
    def address_for(slug)
      format(address_pattern, slug: slug)
    rescue KeyError, ArgumentError
      raise ConfigError, "address_pattern must be a format string using %{slug}, such as replies+%{slug}@forum.example.com"
    end
  end
end
