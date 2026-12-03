# frozen_string_literal: true

require "yaml"
require_relative "config_error"

module ForumSetup
  # One project's category: how it looks, its description, and its topic
  # template. `about` and `template` hold the Markdown text. The category
  # is the `forum:` part of the project's YAML file, which other runbooks
  # share; the rest of the file is theirs. The `forum:` part gives the paths
  # of the two Markdown files, relative to the folder of the YAML file.
  # `github_repository` is the repository the `github:` part declares, if any.
  ProjectConfig = Data.define(:name, :slug, :color, :text_color, :style, :emoji, :about, :template, :github_repository) do
    def self.load(path)
      file = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless file.is_a?(Hash)

      data = file["forum"]
      raise ConfigError, "#{path}: missing the forum part, a mapping" unless data.is_a?(Hash)

      folder = File.dirname(path)
      new(
        name: required(data, "name", path), slug: required(data, "slug", path),
        color: color(data, "color", path), text_color: color(data, "text_color", path),
        style: required(data, "style", path), emoji: data["emoji"],
        about: read(folder, required(data, "about", path)),
        template: read(folder, required(data, "template", path)),
        github_repository: github_repository(file)
      )
    rescue Errno::ENOENT => error
      raise ConfigError, "#{path}: #{error.message}"
    rescue Psych::Exception => error
      raise ConfigError, "#{path}: #{error.message}"
    end

    def self.required(data, name, path)
      value = data[name]
      raise ConfigError, "#{path}: missing forum.#{name}" if value.nil? || value.to_s.empty?

      value.to_s
    end

    # The category's color named `name`: a string of six hexadecimal digits,
    # as Discourse takes it. YAML reads an unquoted `000000` as the number 0,
    # and Discourse would get another color without a word, so a value that
    # isn't a string is refused with the advice to quote it.
    def self.color(data, name, path)
      value = data[name]
      return required(data, name, path) if value.nil? || value == ""

      unless value.is_a?(String)
        raise ConfigError, "#{path}: forum.#{name} must be a string of six hexadecimal digits, but YAML read it " \
                           "as #{value.inspect}. Quote it, such as #{name}: \"000000\""
      end
      return value if value.match?(/\A\h{6}\z/)

      raise ConfigError, "#{path}: forum.#{name} must be six hexadecimal digits with no #, such as \"A2C93E\", " \
                         "not #{value.inspect}"
    end

    # The repository the file's `github:` part names, or nil. The forum setup
    # asks GitHub about it only to report; it checks nothing else of that part.
    def self.github_repository(file)
      github = file["github"]
      github["repository"].to_s if github.is_a?(Hash) && github["repository"]
    end

    def self.read(folder, relative)
      File.read(File.join(folder, relative))
    end

    # The JSON body of POST /categories.json.
    def creation_body
      { name: name, slug: slug, color: color, text_color: text_color,
        style_type: style, emoji: emoji }.compact
    end
  end
end
