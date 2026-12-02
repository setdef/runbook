# frozen_string_literal: true

module RepoSetup
  # Opens a file or an address the way the system does when a person
  # double-clicks it, which for a web page or an address means the default
  # browser. The script waits for nothing: some openers run the browser
  # itself and return only when it quits.
  class Opener
    # The command did not start. The message says why.
    class Failed < StandardError; end

    attr_reader :command

    # The opener for the system that `host_os` (RbConfig's "host_os") names:
    # open on macOS, explorer.exe on Windows, xdg-open elsewhere.
    def self.for(host_os)
      new(case host_os
          when /darwin/ then ["open"]
          when /mswin|mingw/ then ["explorer.exe"]
          else ["xdg-open"]
          end)
    end

    # `command` is an argument array, run with no shell, with the target
    # appended.
    def initialize(command)
      @command = command
    end

    # Starts the command for `target`, with no standard input, so that it
    # can't take what the person types next.
    def call(target)
      Process.detach(Process.spawn(*@command, target, in: File::NULL))
      nil
    rescue SystemCallError => error
      raise Failed, "#{@command.first}: #{error.message}"
    end
  end
end
