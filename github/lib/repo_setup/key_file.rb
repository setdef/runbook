# frozen_string_literal: true

require_relative "usage_error"

module RepoSetup
  # The file that receives a GitHub App's private key. It must not exist
  # yet: the script never overwrites a file, since the one in the way may be
  # another App's only copy of its key.
  class KeyFile
    # The key could not be written. The message names the file, never the key.
    class NotWritten < StandardError; end

    # Owner-only on systems that keep Unix file modes. On Windows, Ruby
    # sets no permissions, and the file takes those of its folder.
    MODE = 0o600

    def initialize(path)
      @path = path
    end

    def to_s = @path

    # Raises UsageError when the file exists (a link counts, even to nothing) or its folder doesn't, so that
    # the script stops before anything is registered.
    def check
      raise UsageError, "#{@path} exists: give a file that doesn't, so no key is overwritten" if File.exist?(@path) || File.symlink?(@path)

      folder = File.dirname(@path)
      raise UsageError, "#{folder} is not a folder: make it first" unless File.directory?(folder)
    end

    # Creates the file, only if it doesn't exist, and writes `pem` to it.
    def write(pem)
      File.open(@path, File::WRONLY | File::CREAT | File::EXCL | File::BINARY, MODE) { |file| file.write(pem) }
    rescue SystemCallError => error
      raise NotWritten, "could not write the private key to #{@path}: #{error.message}"
    end
  end
end
