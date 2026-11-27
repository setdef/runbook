# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require "json"
require "forum_setup"
require_relative "fake_discourse"
require_relative "fake_github"

# Writes config files into a temporary folder for one test.
module ConfigFiles
  SITE = <<~YAML
    url: https://forum.example.com/
    api_user: admin
    api_key:
      op_reference: op://VAULT/ITEM/FIELD
    address_pattern: "replies+%{slug}@forum.example.com"
  YAML

  PROJECT = <<~YAML
    forum:
      name: Widget
      slug: widget
      color: A2C93E
      text_color: "000000"
      style: emoji
      emoji: link
      about: widget/about.md
      template: widget/template.md
  YAML


  def setup
    super
    @dir = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@dir, "widget"))
    write("forum.yml", SITE)
    write("widget.yml", PROJECT)
    write("widget/about.md", "About \"Widget\"\n\nSecond paragraph.\n")
    write("widget/template.md", "**What I ran:**\n\n**What happened:**\n")
  end

  def teardown
    FileUtils.remove_entry(@dir)
    super
  end

  def write(name, text)
    FileUtils.mkdir_p(File.dirname(File.join(@dir, name)))
    File.write(File.join(@dir, name), text)
  end

  def path(name) = File.join(@dir, name)
end
