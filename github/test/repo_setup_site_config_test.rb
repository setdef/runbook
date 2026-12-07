# frozen_string_literal: true

require_relative "test_helper"

class RepoSetupSiteConfigTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "github.yml")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def load_config(yaml, windows: false)
    File.write(@path, yaml)
    RepoSetup::SiteConfig.load(@path, windows: windows)
  end

  def test_loads_each_collaborator_with_its_role
    config = load_config("collaborators:\n  some-bot: maintain\n  other-bot: triage\n")

    assert_equal({ "some-bot" => "maintain", "other-bot" => "triage" }, config.collaborators)
  end

  def test_forum_url_is_optional_and_loses_its_trailing_slash
    assert_nil load_config("collaborators: {}\n").forum_url
    assert_equal "https://forum.example.com", load_config("forum_url: https://forum.example.com/\ncollaborators: {}\n").forum_url
  end

  def test_a_forum_url_that_is_not_text_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("forum_url: [1]\ncollaborators: {}\n") }
  end

  def test_an_empty_collaborators_mapping_is_allowed
    assert_empty load_config("collaborators: {}\n").collaborators
  end

  def test_a_role_outside_githubs_five_is_a_config_error_that_lists_them
    error = assert_raises(RepoSetup::ConfigError) { load_config("collaborators:\n  some-bot: owner\n") }

    assert_includes error.message, "some-bot"
    assert_includes error.message, "pull, triage, push, maintain, admin"
  end

  def test_a_missing_collaborators_mapping_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("other: 1\n") }
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: [a]\n") }
    assert_raises(RepoSetup::ConfigError) { load_config("- a\n") }
  end

  def test_a_missing_file_says_to_copy_the_example
    error = assert_raises(RepoSetup::ConfigError) { RepoSetup::SiteConfig.load(File.join(@dir, "none.yml")) }

    assert_includes error.message, "github.example.yml"
  end

  def test_bad_yaml_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: [") }
  end

  def test_local_folders_and_local_root_are_optional
    config = load_config("collaborators: {}\n")

    assert_empty config.local_folders
    assert_nil config.local_root
    assert_nil config.local_folder(RepoSetup::RepositoryName.parse("setdef/widget"), home: "/home/me")
  end

  def test_a_listed_repository_has_its_folder_whatever_the_case_of_its_name
    config = load_config("collaborators: {}\nlocal_folders:\n  setdef/Widget: /src/w\n  setdef/gadget: ~/g\n")

    assert_equal "/src/w", config.local_folder(RepoSetup::RepositoryName.parse("SetDef/widget"), home: "/home/me")
    assert_equal "/home/me/g", config.local_folder(RepoSetup::RepositoryName.parse("setdef/gadget"), home: "/home/me")
  end

  def test_the_local_root_holds_org_and_name_for_a_repository_the_map_does_not_list
    config = load_config("collaborators: {}\nlocal_root: ~/code\nlocal_folders:\n  setdef/a: /src/a\n")

    assert_equal "/home/me/code/setdef/b", config.local_folder(RepoSetup::RepositoryName.parse("setdef/b"), home: "/home/me")
    assert_equal "/src/a", config.local_folder(RepoSetup::RepositoryName.parse("setdef/a"), home: "/home/me")
  end

  def test_a_relative_folder_is_a_config_error
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: {}\nlocal_folders:\n  setdef/a: code/a\n") }
    assert_raises(RepoSetup::ConfigError) { load_config("collaborators: {}\nlocal_root: code\n") }
  end

  def test_on_windows_a_folder_may_start_with_a_drive_letter_and_a_slash_or_a_backslash
    config = load_config("collaborators: {}\nlocal_root: 'C:\\Users\\you\\code'\nlocal_folders:\n  setdef/a: d:/src/a\n", windows: true)
    name = RepoSetup::RepositoryName

    assert_equal "d:/src/a", config.local_folder(name.parse("setdef/a"), home: "C:/Users/you")
    assert_equal "C:\\Users\\you\\code/setdef/b", config.local_folder(name.parse("setdef/b"), home: "C:/Users/you")
  end

  def test_on_windows_a_folder_may_still_start_with_a_slash_or_a_tilde
    config = load_config("collaborators: {}\nlocal_root: /src\nlocal_folders:\n  setdef/a: ~/a\n", windows: true)

    assert_equal "/src", config.local_root
    assert_equal "C:/Users/you/a", config.local_folder(RepoSetup::RepositoryName.parse("setdef/a"), home: "C:/Users/you")
  end

  def test_on_windows_a_drive_letter_without_a_separator_is_a_config_error_that_names_the_forms
    error = assert_raises(RepoSetup::ConfigError) { load_config("collaborators: {}\nlocal_root: C:code\n", windows: true) }

    assert_equal "#{@path}: local_root must be a folder that starts with /, ~/, or a drive letter, a colon, and / or \\, such as C:/", error.message
  end

  def test_off_windows_a_drive_letter_is_a_relative_folder_and_a_config_error_that_names_the_two_forms
    ["C:/Users/you/code", "C:\\Users\\you\\code"].each do |folder|
      error = assert_raises(RepoSetup::ConfigError, folder) { load_config("collaborators: {}\nlocal_root: '#{folder}'\n") }

      assert_equal "#{@path}: local_root must be a folder that starts with / or ~/", error.message
    end
  end

  def test_local_folders_that_are_not_a_mapping_of_repository_to_path_are_a_config_error
    ["local_folders: [a]", "local_folders:\n  widget: /a", "local_folders:\n  setdef/a: 3", "local_root: 3"].each do |yaml|
      assert_raises(RepoSetup::ConfigError, yaml) { load_config("collaborators: {}\n#{yaml}\n") }
    end
  end

  def key_source(yaml) = load_config(yaml).key_source(@path)

  def test_app_key_is_optional
    assert_nil key_source("collaborators: {}\n")
  end

  def test_app_key_takes_a_secret_reference_or_a_file
    reference = key_source("collaborators: {}\napp_key:\n  op_reference: op://Private/Cutter for setdef/private key\n")
    file = key_source("collaborators: {}\napp_key:\n  file: ~/keys/cutter.pem\n")

    assert_equal [RepoSetup::OpReference.new(vault: "Private", item: "Cutter for setdef", field: "private key"), nil],
                 [reference.op_reference, reference.file]
    assert_equal [nil, "~/keys/cutter.pem"], [file.op_reference, file.file]
  end

  # Only register_app.rb uses app_key, so a mistake in it stops no other script.
  def test_loading_the_site_file_leaves_a_malformed_app_key_alone
    config = load_config("collaborators:\n  some-bot: maintain\napp_key:\n  op_reference: op://V/I\n  file: [a]\n")

    assert_equal({ "some-bot" => "maintain" }, config.collaborators)
  end

  def test_an_app_key_with_both_sources_neither_or_an_environment_variable_is_a_config_error
    ["app_key:\n  op_reference: op://V/I/F\n  file: /k", "app_key: {}", "app_key:\n  env: APP_KEY", "app_key: op://V/I/F"].each do |yaml|
      error = assert_raises(RepoSetup::ConfigError, yaml) { key_source("collaborators: {}\n#{yaml}\n") }

      assert_match(/\A#{Regexp.escape(@path)}: (under app_key, give op_reference or file, not both|app_key must have)/, error.message)
    end
  end

  def test_an_app_key_reference_that_is_not_a_vault_an_item_and_a_field_is_a_config_error
    ["VAULT/ITEM/FIELD", "op://V/I", "op://V/I/S/F", "op://V/I/a:b", "op://V/-I/F"].each do |reference|
      error = assert_raises(RepoSetup::ConfigError, reference) do
        key_source("collaborators: {}\napp_key:\n  op_reference: \"#{reference}\"\n")
      end

      assert_includes error.message, "#{@path}: "
      assert_includes error.message, "op_reference"
    end
  end

  def test_an_app_key_file_that_is_not_a_path_is_a_config_error_with_an_example
    error = assert_raises(RepoSetup::ConfigError) { key_source("collaborators: {}\napp_key:\n  file: [a]\n") }

    assert_equal "#{@path}: file must be a path such as ~/keys/cutter-for-setdef.pem", error.message
  end

  def test_app_id_is_optional_and_a_whole_number_above_zero
    assert_nil load_config("collaborators: {}\n").app_id
    assert_equal 123_456, load_config("collaborators: {}\napp_id: 123456\n").app_id
  end

  def test_an_app_id_that_is_not_a_whole_number_above_zero_is_a_config_error
    ["0", "-4", "\"123456\"", "1.5", "Iv1.abc"].each do |value|
      error = assert_raises(RepoSetup::ConfigError, value) { load_config("collaborators: {}\napp_id: #{value}\n") }

      assert_equal "#{@path}: app_id must be the GitHub App's ID, a whole number such as 123456, without quotes",
                   error.message
    end
  end

  def test_the_cutter_app_id_is_the_app_id
    assert_equal 42, load_config("collaborators: {}\napp_id: 42\n").cutter_app_id(@path, "/p/widget.yml")
  end

  def test_the_cutter_app_id_of_a_site_file_with_no_app_id_is_a_config_error_naming_both_files
    error = assert_raises(RepoSetup::ConfigError) { load_config("collaborators: {}\n").cutter_app_id(@path, "/p/widget.yml") }

    assert_includes error.message, "#{@path} has no app_id"
    assert_includes error.message, "/p/widget.yml asks for with cutter_app: true"
  end
end
