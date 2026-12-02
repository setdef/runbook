# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class OpenerTest < Minitest::Test
  def test_picks_the_systems_opener_from_the_host_os
    assert_equal ["open"], RepoSetup::Opener.for("darwin25").command
    assert_equal ["explorer.exe"], RepoSetup::Opener.for("mingw32").command
    assert_equal ["explorer.exe"], RepoSetup::Opener.for("mswin64").command
    assert_equal ["xdg-open"], RepoSetup::Opener.for("linux-gnu").command
    assert_equal ["xdg-open"], RepoSetup::Opener.for("freebsd14").command
  end

  def test_runs_the_command_with_the_target_and_no_standard_input
    Dir.mktmpdir do |dir|
      seen = File.join(dir, "seen")
      script = "File.binwrite(ARGV[0] + '.args', ARGV.join(' ')); File.binwrite(ARGV[0] + '.stdin', $stdin.read.to_s)"
      opener = RepoSetup::Opener.new([RbConfig.ruby, "-e", script])

      assert_nil opener.call(seen)

      wait_for("#{seen}.stdin")
      assert_equal seen, File.binread("#{seen}.args")
      assert_equal "", File.binread("#{seen}.stdin")
    end
  end

  def test_says_why_when_the_command_cannot_start
    opener = RepoSetup::Opener.new(["no-such-opener-here"])

    error = assert_raises(RepoSetup::Opener::Failed) { opener.call("page.html") }

    assert_includes error.message, "no-such-opener-here"
  end

  private

  # The opener runs on without the caller waiting for it, as a browser does.
  def wait_for(path, seconds: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    sleep 0.02 until File.exist?(path) || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  end
end
