# frozen_string_literal: true

require "yaml"
require_relative "config_error"

module ForumSetup
  # One project's category: how it looks, its description, and its topic
  # template. `about` and `template` hold the Markdown text. The category
  # is the `forum:` part of the project's YAML file, which other runbooks
  # share; the rest of the file is theirs. The `forum:` part gives the paths
  # of the two Markdown files, relative to the folder of the YAML file.
  ProjectConfig = Data.define(:name, :slug, :color, :text_color, :style, :emoji, :about, :template) do
    def self.load(path)
      file = YAML.safe_load_file(path)
      raise ConfigError, "#{path}: expected a mapping" unless file.is_a?(Hash)

      data = file["forum"]
      raise ConfigError, "#{path}: missing the forum part, a mapping" unless data.is_a?(Hash)

      folder = File.dirname(path)
      new(
        name: required(data, "name", path), slug: required(data, "slug", path),
        color: required(data, "color", path), text_color: required(data, "text_color", path),
        style: required(data, "style", path), emoji: data["emoji"],
        about: read(folder, required(data, "about", path)),
        template: read(folder, required(data, "template", path))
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
