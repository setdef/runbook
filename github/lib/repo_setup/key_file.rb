# frozen_string_literal: true

require_relative "key_not_saved"
require_relative "usage_error"

module RepoSetup
  # The file that receives a GitHub App's private key. It must not exist
  # yet: the script never overwrites a file, since the one in the way may be
  # another App's only copy of its key.
  class KeyFile
    # Owner-only on systems that keep Unix file modes. On Windows, Ruby
    # sets no permissions, and the file takes those of its folder.
    MODE = 0o600

    # How the file is created: only if it doesn't exist. Where the system also
    # refuses a link, creating it never goes through one; Windows follows it.
    FLAGS = File::WRONLY | File::CREAT | File::EXCL | File::BINARY

    # The file `reserve` created, held open until it holds the key or is released.
    class Reserved
      def initialize(path, file, err: $stderr, delete: File.method(:delete))
        @path = path
        @file = file
        @err = err
        @delete = delete
        @written = false
      end

      # Does nothing: the file exists, so it can take the key.
      def ready = nil

      # Writes the private key of `app`, a RegisteredApp, as `write` does.
      def save(app) = write(app.pem)

      # How to check the key after a run that stopped while saving it: nil,
      # since the file holds the key or is removed, and no command ran.
      def key_check = nil

      # Writes `pem` to the file, makes it durable, and keeps it. Raises
      # KeyNotSaved, without the key in its message, when another program has
      # put another file or a link at the path since `reserve` created it, or
      # while the key was written, or the system can't store the key.
      def write(pem)
        not_written("another program replaced the file") unless ours?

        @file.write(pem)
        @file.flush
        @file.fsync
        not_written("another program replaced the file") unless ours?

        @written = true
        @file.close
      rescue SystemCallError => error
        not_written(KeyFile.reason(error))
      end

      # Closes the file, and removes it unless it holds the key. Removes only
      # the file `reserve` created, never a file or link that another program
      # has put at the path since. Raises nothing when the system won't close
      # or remove it, so that it never hides the error that ended the run: a
      # failed removal is said on `err`.
      def release
        return if @written

        ours = ours?
        close
        remove if ours
      end

      private

      # Ruby keeps bytes it could not flush, so closing the file after a failed
      # write fails again with the error that is already ending the run. Ruby
      # has closed the file by then.
      def close
        @file.close
      rescue SystemCallError
        nil
      end

      def remove
        @delete.call(@path)
      rescue SystemCallError => error
        @err.puts "could not remove the empty file at #{@path}: #{KeyFile.reason(error)}: delete it before you run the script again"
      end

      # Whether the path still holds the file `reserve` created: not another
      # file, and not a link, which Windows follows when it creates a file.
      def ours?
        File.identical?(@path, @file) && !File.symlink?(@path)
      end

      def not_written(reason)
        raise KeyNotSaved, "could not write the private key to #{@path}: #{reason}"
      end
    end

    # What the system says went wrong, as a phrase such as "No space left on
    # device". It leaves out the path and the words Ruby adds around it, so a
    # message that names the file names it once.
    def self.reason(error) = SystemCallError.new(error.errno).message

    # `err` is where the script says what it couldn't do while it ends the
    # run; `delete` removes a file, and raises SystemCallError when it can't.
    # `windows` says whether the file's mode means nothing, as on Windows.
    def initialize(path, err:, delete: File.method(:delete), windows: false)
      @path = path
      @err = err
      @delete = delete
      @windows = windows
    end

    def to_s = @path

    # The commands that check, just before the key exists, that the file can
    # take it, for a dry run: none.
    def would_check = []

    # The commands that saving the key runs, for a dry run: none.
    def would_run = []

    # What a run that saved the key did, for the report.
    def saved = "wrote its private key to #{@path}"

    # What the person has to do to keep the key, for the report's "To do" lines.
    def keeping
      ["keep #{@path} until each repository that uses the App has the key, and out of every repository and cloud " \
       "folder: GitHub keeps no copy of the private key",
       ("this script can't make #{@path} readable by you alone on Windows, so it has its folder's permissions: " \
        "keep it in a folder under your user folder" if @windows)].compact
    end

    # Raises UsageError when the file exists (a link counts, even to nothing) or its folder doesn't, so that
    # the script stops before anything is registered. Creates nothing. When the file exists and
    # is empty, the message says that an earlier run that was stopped may have left it.
    def check
      raise UsageError, in_the_way if File.exist?(@path) || File.symlink?(@path)

      folder = File.dirname(@path)
      raise UsageError, "#{folder} is not a folder: make it first" unless File.directory?(folder)
    end

    # Creates the file, empty, so that a folder the script can't write to
    # stops it before anything is registered, and yields a Reserved to write
    # the key to. Returns what the block returns. When the block ends with no
    # key written, or raises, removes the empty file. Raises UsageError, as
    # `check` does, and also when the system can't create the file.
    def reserve
      check
      reserved = Reserved.new(@path, create, err: @err, delete: @delete)
      yield reserved
    ensure
      reserved&.release
    end

    private

    # An empty file may be the one an earlier run reserved and never got to
    # remove, since a run ended by SIGKILL can't clean up after itself.
    def in_the_way
      message = "#{@path} exists: give a file that doesn't, so no key is overwritten"
      return message unless File.file?(@path) && File.zero?(@path)

      "#{message}. It is empty, so it may be left over from an earlier run that was stopped: delete it if it holds nothing"
    end

    def create
      File.open(@path, FLAGS, MODE)
    rescue SystemCallError => error
      raise UsageError, "could not create #{@path}: #{KeyFile.reason(error)}: give a file in a folder you can write to"
    end
  end
end
