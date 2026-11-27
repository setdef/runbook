# frozen_string_literal: true

require_relative "test_helper"

class RepoSetupManPageTest < Minitest::Test
  def test_prints_the_header_comment_without_comment_marks
    Dir.mktmpdir do |dir|
      script = File.join(dir, "tool.rb")
      File.write(script, "#!/usr/bin/env ruby\n# ====\n# tool - does a thing\n# ====\n#\n# SYNOPSIS\n#     tool\n# ====\n\nputs 1\n")

      assert_equal "tool - does a thing\n\nSYNOPSIS\n    tool\n", RepoSetup::ManPage.new(script).to_s
    end
  end

  def test_the_real_script_has_a_man_page
    script = File.expand_path("../new_repo_setup/new_repo_setup.rb", __dir__)

    assert_includes RepoSetup::ManPage.new(script).to_s, "EXIT STATUS"
  end
end
