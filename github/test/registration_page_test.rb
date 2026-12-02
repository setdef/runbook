# frozen_string_literal: true

require_relative "test_helper"
require "cgi/escape"

class RegistrationPageTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    @manifest = RepoSetup::AppManifest.new(org: "setdef", name: %q(Cutter <"&'> for setdef))
    @page = RepoSetup::RegistrationPage.new(@manifest, "the-state")
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def test_the_form_posts_the_manifest_to_github_with_the_state
    html = @page.html

    assert_includes html, %(<form action="https://github.com/organizations/setdef/settings/apps/new?state=the-state" method="post">)
    value = html[/name="manifest" value="([^"]*)"/, 1]
    assert_equal JSON.parse(@manifest.to_json), JSON.parse(CGI.unescapeHTML(value))
  end

  def test_escapes_the_name_in_the_text
    refute_includes @page.html, %(<"&'>)
  end

  def test_writes_the_page_in_a_private_folder_and_removes_it_afterward
    seen = nil
    @page.write(tmpdir: @tmp) do |path|
      seen = path
      assert_equal @page.html, File.read(path)
      assert_equal File.join(@tmp, File.basename(File.dirname(path)), "register_app.html"), path
    end

    refute File.exist?(File.dirname(seen))
  end

  def test_removes_the_folder_when_the_block_fails
    seen = nil
    assert_raises(RuntimeError) do
      @page.write(tmpdir: @tmp) do |path|
        seen = path
        raise "stop"
      end
    end

    refute File.exist?(File.dirname(seen))
  end
end
