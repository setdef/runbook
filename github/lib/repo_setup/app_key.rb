# frozen_string_literal: true

require "shellwords"
require_relative "command_failed"
require_relative "key_file"

module RepoSetup
  # The private key of setdef/Cutter's GitHub App, where `app_key` in the
  # site file says register_app.rb saved it: a file, or a 1Password item.
  # Each place reads the key only when its `read` is called, as an IO's
  # `read` does, so that a runner reads it only for a command that runs.
  # The key never appears in a message.
  module AppKey
    # The place `source`, a Runbook::SecretSource, names. `paths` is the
    # UserPath that a relative file is taken from; `runner` runs `op`; `log`
    # is where the script says what it is about to do.
    def self.at(source, paths:, runner:, log:)
      return InFile.new(paths.resolve(source.file)) if source.file

      InOnePassword.new(source.op_reference, runner: runner, log: log)
    end

    # `pem`, when it looks like a private key in PEM form: it starts with
    # "-----BEGIN " and has at least three lines, one to start it, one to end
    # it, and base64 between them. Raises CommandFailed, naming
    # `place` and not the key, when it isn't, as when a store gave the key
    # back on one line.
    def self.checked(pem, place, check = nil)
      return pem if pem.start_with?("-----BEGIN ") && pem.lines.size > 2

      raise CommandFailed, "#{place} doesn't hold a private key in PEM form on several lines, so the script stored " \
                           "nothing.#{" #{check}" if check}"
    end

    # A key in a file.
    class InFile
      # `path` is absolute.
      def initialize(path)
        @path = path
      end

      # The place, as a message names it: "the file PATH".
      def to_s = "the file #{@path}"

      # The key. Raises CommandFailed when the file can't be read or holds no key.
      def read
        AppKey.checked(File.binread(@path), to_s)
      rescue SystemCallError => error
        raise CommandFailed, "could not read the App's private key from #{@path}: #{KeyFile.reason(error)}"
      end
    end

    # A key in a 1Password item, which `op read` gives back.
    class InOnePassword
      # `reference` is an OpReference.
      def initialize(reference, runner:, log:)
        @reference = reference
        @runner = runner
        @log = log
      end

      # The place, as a message names it: "1Password's op://...".
      def to_s = "1Password's #{@reference}"

      # The key, which `op read` writes on standard output. Says on the log
      # what it runs first. Raises CommandFailed, with what `op` says, when
      # `op` fails, and when what it gives is no key.
      def read
        argv = ["op", "read", @reference.to_s]
        @log.puts "About to read the App's private key from 1Password: #{Shellwords.join(argv)}"
        result = @runner.call(argv)
        raise CommandFailed, "#{Shellwords.join(argv)} failed: #{result.stderr.strip}" unless result.success?

        AppKey.checked(result.stdout, to_s, "Check what it gives back: op read '#{@reference}' | wc -l prints its " \
                                            "number of lines, never the key.")
      end
    end
  end
end
