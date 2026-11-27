# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require "fileutils"

# Runs the forum script as a person would, in a fresh Ruby process that loads
# nothing but what the script requires itself. A constant the code uses
# without requiring its library passes every other test, because the test
# helper loads that library, and fails here. A dry run answers the forum
# itself, so no stub server is needed.
class ForumScriptsTest < Minitest::Test
  SCRIPT = File.expand_path("../new_project_setup/new_project_setup.rb", __dir__)

  def setup
    @dir = Dir.mktmpdir
    write("api-key", "secret-key\n", mode: 0o600)
    write("forum.yml", <<~YAML)
      url: https://forum.example.com
      api_user: admin
      api_key:
        file: #{File.join(@dir, 'api-key')}
      address_pattern: "replies+%{slug}@forum.example.com"
    YAML
    write("widget.yml", <<~YAML)
      forum:
        name: Widget
        slug: widget
        color: A2C93E
        text_color: "000000"
        style: emoji
        about: about.md
        template: template.md
    YAML
    write("about.md", "About Widget\n")
    write("template.md", "**What happened:**\n")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_runs_in_a_fresh_process
    out, err, status = Open3.capture3({ "RUBYOPT" => nil, "RUBYLIB" => nil }, RbConfig.ruby, SCRIPT, "--dry-run",
                                      "--site", File.join(@dir, "forum.yml"), File.join(@dir, "widget.yml"), chdir: @dir)

    assert_equal 0, status.exitstatus, err
    assert_includes out, "/categories/CATEGORY_ID.json"
    refute_includes out + err, "secret-key"
  end

  private

  def write(name, text, mode: 0o644)
    File.write(File.join(@dir, name), text)
    File.chmod(mode, File.join(@dir, name))
  end
end
