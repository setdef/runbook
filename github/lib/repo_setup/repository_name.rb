# frozen_string_literal: true

require_relative "usage_error"

module RepoSetup
  # A repository's name as GitHub writes it, ORG/NAME.
  RepositoryName = Data.define(:owner, :name) do
    PART = /[A-Za-z0-9._-]+/

    def self.parse(text)
      match = %r{\A(#{PART})/(#{PART})\z}o.match(text.to_s)
      raise UsageError, "#{text.inspect} is not a repository name written ORG/NAME" unless match

      new(owner: match[1], name: match[2])
    end

    def to_s = "#{owner}/#{name}"
    def https_url = "https://github.com/#{self}.git"

    # Where the project's local folder is by default: ~/Developer/ORG/NAME.
    def local_folder(home) = File.join(home, "Developer", owner, name)
  end
end
