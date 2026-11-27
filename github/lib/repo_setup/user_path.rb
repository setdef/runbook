# frozen_string_literal: true

module RepoSetup
  # Turns a path typed on a command line into an absolute path: a path that
  # starts with `~/` is taken from the home folder, a relative path from the
  # current folder, and an absolute path as given.
  class UserPath
    def initialize(home:, cwd:)
      @home = home
      @cwd = cwd
    end

    def resolve(path)
      path.start_with?("~/") ? File.join(@home, path.delete_prefix("~/")) : File.expand_path(path, @cwd)
    end
  end
end
