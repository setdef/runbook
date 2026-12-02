# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require "json"
require "repo_setup"
require_relative "fake_machine"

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
