# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require "json"
require "repo_setup"
require_relative "fake_machine"

# Tells whether a Ruby program that a test started has stopped, without
# `Process.kill(0, pid)`, which says a killed process is still there on
# Windows. The program writes the time to a file every 50 ms; once it has
# been stopped, the file stops changing.
module Heartbeat
  # Ruby code that makes the program beat into `path`.
  def beating(path) = "loop { File.write(#{path.inspect}, Time.now.to_f.to_s); sleep 0.05 }"

  # Whether the program has stopped. A program that was stopped before it
  # started has left no file, and has stopped.
  def stopped_beating?(path)
    return true unless File.exist?(path)

    before = File.read(path)
    sleep 0.5
    File.read(path) == before
  end
end

# The tag rulesets of a repository the new-repository script has set up, as
# GitHub answers for each one.
TAG_RULESETS = [
  { "name" => "Release tags", "target" => "tag", "source_type" => "Repository", "enforcement" => "active",
    "conditions" => { "ref_name" => { "include" => ["refs/tags/**/v[0-9]*"], "exclude" => [] } },
    "rules" => [{ "type" => "update" }, { "type" => "deletion" }], "bypass_actors" => [] },
  { "name" => "Release 1.0.0", "target" => "tag", "source_type" => "Repository", "enforcement" => "active",
    "conditions" => { "ref_name" => { "include" => ["refs/tags/**/v1.0.0"], "exclude" => [] } },
    "rules" => [{ "type" => "creation" }, { "type" => "update" }, { "type" => "deletion" }],
    "bypass_actors" => [{ "actor_id" => 5, "actor_type" => "RepositoryRole", "bypass_mode" => "always" }] }
].freeze
