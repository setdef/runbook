# frozen_string_literal: true

require_relative "test_helper"
require_relative "script_runs"

# The setup of a test that runs the scripts on the project file of
# setdef/widget, which says it publishes through Homebrew unless
# `write_project` gives other keys.
module PublisherRuns
  include ScriptRuns

  def setup
    @home = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
    @machine = FakeMachine.new
    @config = File.join(@home, "github.yml")
    @project = File.join(@home, "widget.yml")
    File.write(@config, "collaborators: {}\nlocal_folders:\n  #{SLUG}: #{File.join(@home, 'code', 'widget')}\n")
    write_project("homebrew: true")
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  def write_project(*keys)
    File.write(@project, "github:\n  repository: #{SLUG}\n  visibility: public\n#{keys.map { "  #{_1}\n" }.join}")
  end
end
