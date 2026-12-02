# frozen_string_literal: true

require_relative "usage_error"

module RepoSetup
  # A repository's name as GitHub writes it, ORG/NAME.
  RepositoryName = Data.define(:owner, :name) do
    # What the owner or the name of a repository looks like: letters, digits, dots,
    # underscores, and hyphens.
    PART = /[A-Za-z0-9._-]+/

    def self.parse(text)
      match = %r{\A(#{PART})/(#{PART})\z}o.match(text.to_s)
      raise UsageError, "#{text.inspect} is not a repository name written ORG/NAME" unless match

      new(owner: match[1], name: match[2])
    end

    # A GitHub address in any of the three forms Git accepts for it, with the owner and
    # the name captured.
    REMOTE = %r{\A(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)(#{PART})/(#{PART})\z}io

    def to_s = "#{owner}/#{name}"

    # The address `origin` gets when the script sets it: SSH.
    def ssh_url = "git@github.com:#{self}.git"

    # Whether `url` is this repository's address in any of the three forms Git
    # accepts for GitHub (HTTPS, scp-style SSH, and ssh://), with or without
    # ".git". GitHub ignores case in owner and name, so this does too.
    def remote?(url)
      match = REMOTE.match(url.to_s)
      !match.nil? && "#{match[1]}/#{match[2].delete_suffix('.git')}".casecmp?(to_s)
    end

  end
end
