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

  def test_the_real_script_documents_roles_the_project_file_and_the_config
    page = RepoSetup::ManPage.new(File.expand_path("../new_repo_setup/new_repo_setup.rb", __dir__)).to_s

    assert_includes page, "--config FILE"
    assert_includes page, "PROJECT_FILE"
    assert_includes page, "github.yml"
    assert_includes page, "forum part"
    %w[--discussions --forum-category --public --private --description].each { |option| refute_includes page, option }
  end

  def test_the_audit_script_has_a_man_page_that_says_it_changes_nothing
    script = File.expand_path("../audit/audit.rb", __dir__)

    page = RepoSetup::ManPage.new(script).to_s
    assert_includes page, "EXIT STATUS"
    assert_includes page, "changes nothing"
  end

  def test_the_scripts_that_run_gh_say_how_long_each_command_may_run
    %w[new_repo_setup/new_repo_setup.rb audit/audit.rb].each do |script|
      page = RepoSetup::ManPage.new(File.expand_path("../#{script}", __dir__)).to_s.gsub(/\s+/, " ")

      assert_includes page, "#{RepoSetup::CommandRunner::TIMEOUT} seconds", script
    end
  end

  def test_the_register_app_script_has_a_man_page_with_every_option
    page = RepoSetup::ManPage.new(File.expand_path("../register_app/register_app.rb", __dir__)).to_s

    assert_includes page, "EXIT STATUS"
    %w[--org --name --config --op --dry-run --help app_key op_reference].each { |option| assert_includes page, option }
  end

  def test_the_register_app_script_has_no_key_file_option
    page = RepoSetup::ManPage.new(File.expand_path("../register_app/register_app.rb", __dir__)).to_s

    refute_includes page, "--key-file"
  end
end
