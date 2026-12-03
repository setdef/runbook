# frozen_string_literal: true

require_relative "test_helper"

class KeyFileTest < Minitest::Test
  PEM = "-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n"

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "app.pem")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def key_file(path = @path) = RepoSetup::KeyFile.new(path)

  def test_writes_the_key_as_given
    key_file.write(PEM)

    assert_equal PEM, File.binread(@path)
  end

  # Windows keeps no Unix file modes: Ruby reports every file there that
  # isn't read-only as 0644, whatever the mode it was created with.
  def test_only_the_owner_may_read_or_write_it_where_the_system_keeps_modes
    key_file.write(PEM)

    assert_equal File::ALT_SEPARATOR ? 0o644 : 0o600, File.stat(@path).mode & 0o777
  end

  def test_check_passes_for_a_new_file_in_a_folder_that_exists
    assert_nil key_file.check
  end

  def test_check_refuses_a_file_that_exists_and_leaves_it_alone
    File.write(@path, "mine")

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    assert_includes error.message, @path
    assert_equal "mine", File.read(@path)
  end

  # A link to nothing isn't a file that exists, yet creating the key file
  # through it fails, after the App is registered.
  def test_check_refuses_a_link_to_nothing_and_leaves_it_alone
    File.symlink(File.join(@dir, "nothing"), @path)

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    assert_includes error.message, @path
    assert File.symlink?(@path)
  end

  def test_check_refuses_a_folder_that_does_not_exist
    path = File.join(@dir, "missing", "app.pem")

    error = assert_raises(RepoSetup::UsageError) { key_file(path).check }

    assert_includes error.message, File.join(@dir, "missing")
  end

  def test_write_refuses_a_file_that_appeared_since_the_check_without_printing_the_key
    File.write(@path, "mine")

    error = assert_raises(RepoSetup::KeyFile::NotWritten) { key_file.write(PEM) }

    assert_equal "mine", File.read(@path)
    refute_includes error.message, "MIIE"
    assert_includes error.message, @path
  end

  def test_to_s_is_the_path
    assert_equal @path, key_file.to_s
  end
end
