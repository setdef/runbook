# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require "json"
require "repo_setup"
require_relative "fake_machine"
