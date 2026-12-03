# frozen_string_literal: true

require_relative "test_helper"

class ManPageTest < Minitest::Test
  def test_prints_the_header_comment_without_comment_marks
    Dir.mktmpdir do |dir|
      script = File.join(dir, "tool.rb")
      File.write(script, <<~RUBY)
        #!/usr/bin/env ruby
        # ====
        # tool - does a thing
        # ====
        #
        # SYNOPSIS
        #     tool [OPTIONS]
        # ====

        puts 1
      RUBY

      assert_equal "tool - does a thing\n\nSYNOPSIS\n    tool [OPTIONS]\n", ForumSetup::ManPage.new(script).to_s
    end
  end

  def test_the_real_script_has_a_man_page
    script = File.expand_path("../new_project_setup/new_project_setup.rb", __dir__)

    assert_includes ForumSetup::ManPage.new(script).to_s, "EXIT STATUS"
  end

  def test_the_real_script_says_how_long_the_key_command_may_run
    script = File.expand_path("../new_project_setup/new_project_setup.rb", __dir__)

    assert_includes ForumSetup::ManPage.new(script).to_s.gsub(/\s+/, " "), "#{ForumSetup::ApiKey::TIMEOUT} seconds"
  end
end
