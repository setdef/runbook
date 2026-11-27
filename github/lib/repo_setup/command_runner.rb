# frozen_string_literal: true

require_relative "command_result"

module RepoSetup
  # The port to the operating system: runs an argument array, with no shell,
  # and returns a CommandResult. `write` says whether the command changes
  # anything; it matters to the runners that wrap this one.
  #
  # The command gets the caller's own standard input, never a pipe, so that a
  # command which insists on a terminal (the maintainer's `gh` refuses a caller
  # with no terminal on standard input or output) sees the person's terminal.
  # Standard output and standard error are captured apart.
  class CommandRunner
    def initialize(stdin: $stdin)
      @stdin = stdin
    end

    def call(argv, write: false) # rubocop:disable Lint/UnusedMethodArgument
      run(argv)
    rescue SystemCallError => error
      CommandResult.new(stdout: "", stderr: "#{argv.first}: #{error.message}\n", success: false)
    end

    private

    def run(argv)
      out_reader, out_writer = IO.pipe
      err_reader, err_writer = IO.pipe
      pid = Process.spawn(*argv, in: @stdin, out: out_writer, err: err_writer)
      out_writer.close
      err_writer.close
      err_thread = Thread.new { err_reader.read }
      out = out_reader.read
      _, status = Process.wait2(pid)
      CommandResult.new(stdout: out, stderr: err_thread.value, success: status.success?)
    ensure
      [out_reader, out_writer, err_reader, err_writer].each { |io| io&.close unless io&.closed? }
    end
  end
end
