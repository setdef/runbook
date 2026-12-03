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

  # A name longer than any system's limit for one file name, so that
  # creating the file fails even though `check` finds nothing in the way.
  def uncreatable_path = File.join(@dir, "k" * 300)

  def test_reserve_creates_an_empty_file_and_keeps_it_after_the_key_is_written
    key_file.reserve do |reserved|
      assert_equal "", File.binread(@path)
      reserved.write(PEM)
    end

    assert_equal PEM, File.binread(@path)
  end

  # Windows keeps no Unix file modes: Ruby reports every file there that
  # isn't read-only as 0644, whatever the mode it was created with.
  def test_only_the_owner_may_read_or_write_it_where_the_system_keeps_modes
    key_file.reserve { |reserved| reserved.write(PEM) }

    assert_equal File::ALT_SEPARATOR ? 0o644 : 0o600, File.stat(@path).mode & 0o777
  end

  def test_reserve_returns_what_the_block_returns
    assert_equal :done, key_file.reserve { :done }
  end

  def test_reserve_removes_the_empty_file_it_made_when_no_key_is_written
    key_file.reserve { refute_empty Dir.children(@dir) }

    assert_empty Dir.children(@dir)
  end

  def test_reserve_removes_the_empty_file_it_made_when_the_block_raises_and_lets_the_error_through
    assert_raises(Interrupt) { key_file.reserve { raise Interrupt } }

    assert_empty Dir.children(@dir)
  end

  def test_reserve_refuses_a_file_that_exists_and_leaves_it_alone
    File.write(@path, "mine")

    error = assert_raises(RepoSetup::UsageError) { key_file.reserve { flunk "yielded" } }

    assert_includes error.message, @path
    assert_equal "mine", File.read(@path)
  end

  def test_reserve_refuses_a_link_to_nothing_and_leaves_it_alone
    File.symlink(File.join(@dir, "nothing"), @path)

    assert_raises(RepoSetup::UsageError) { key_file.reserve { flunk "yielded" } }

    assert File.symlink?(@path)
    refute File.exist?(File.join(@dir, "nothing"))
  end

  # Another program can put a file, or a link, at the path after `check` has
  # looked and before the file is created, so creating it must refuse both.
  def key_file_that_misses_what_is_in_the_way
    key_file.tap { |file| file.define_singleton_method(:check) { nil } }
  end

  def test_a_file_that_appears_after_the_check_is_refused_and_left_alone
    File.write(@path, "mine")

    assert_raises(RepoSetup::UsageError) { key_file_that_misses_what_is_in_the_way.reserve { flunk "yielded" } }

    assert_equal "mine", File.read(@path)
  end

  # Windows creates a file through a link even with File::EXCL, so there the
  # link is refused when the key is about to be written, and the target gets no key.
  def test_a_link_that_appears_after_the_check_never_receives_the_key
    nothing = File.join(@dir, "nothing")
    File.symlink(nothing, @path)

    assert_raises(RepoSetup::UsageError, RepoSetup::KeyFile::NotWritten) do
      key_file_that_misses_what_is_in_the_way.reserve { |reserved| reserved.write(PEM) }
    end

    assert File.symlink?(@path)
    refute_includes(File.exist?(nothing) ? File.binread(nothing) : "", "MIIE")
  end

  def test_a_link_to_the_file_made_put_in_its_place_gets_no_key_and_is_left_alone
    made = File.join(@dir, "made.pem")
    file = File.open(made, File::WRONLY | File::CREAT | File::EXCL)
    File.symlink(made, @path)
    reserved = RepoSetup::KeyFile::Reserved.new(@path, file)

    error = assert_raises(RepoSetup::KeyFile::NotWritten) { reserved.write(PEM) }
    reserved.release

    assert_includes error.message, "another program replaced the file"
    assert File.symlink?(@path)
    assert_equal "", File.binread(made)
  end

  def test_reserve_refuses_a_folder_that_does_not_exist
    path = File.join(@dir, "missing", "app.pem")

    error = assert_raises(RepoSetup::UsageError) { key_file(path).reserve { flunk "yielded" } }

    assert_includes error.message, File.join(@dir, "missing")
  end

  def test_reserve_refuses_a_file_the_system_cannot_create_as_bad_usage
    error = assert_raises(RepoSetup::UsageError) { key_file(uncreatable_path).reserve { flunk "yielded" } }

    assert_includes error.message, "could not create #{uncreatable_path}"
    assert_equal 1, error.message.scan(uncreatable_path).size, "names the file once"
    refute_includes error.message, "rb_sysopen"
  end

  # Windows won't let another program move or delete a file the script holds
  # open, so the replacement is set up directly: a handle on one file, and
  # another file at the path.
  def test_a_file_put_in_its_place_during_the_run_is_left_alone_and_gets_no_key
    File.write(@path, "mine")
    made = File.open(File.join(@dir, "made.pem"), File::WRONLY | File::CREAT | File::EXCL)
    reserved = RepoSetup::KeyFile::Reserved.new(@path, made)

    error = assert_raises(RepoSetup::KeyFile::NotWritten) { reserved.write(PEM) }
    reserved.release

    refute_includes error.message, "MIIE"
    assert_includes error.message, "could not write the private key to #{@path}: another program replaced the file"
    assert_equal "mine", File.read(@path)
    assert_equal "", File.binread(File.join(@dir, "made.pem"))
  end

  def test_a_failed_write_says_so_without_printing_the_key_and_release_removes_the_file
    file = File.open(@path, File::WRONLY | File::CREAT | File::EXCL)
    path = @path
    file.define_singleton_method(:write) { |*| raise Errno::ENOSPC, path }
    reserved = RepoSetup::KeyFile::Reserved.new(@path, file)

    error = assert_raises(RepoSetup::KeyFile::NotWritten) { reserved.write(PEM) }
    reserved.release

    refute_includes error.message, "MIIE"
    assert_includes error.message, "could not write the private key to #{@path}: No space left on device"
    assert_equal 1, error.message.scan(@path).size, "names the file once"
    assert_empty Dir.children(@dir)
  end

  def test_check_passes_for_a_new_file_in_a_folder_that_exists_and_creates_nothing
    assert_nil key_file.check
    assert_empty Dir.children(@dir)
  end

  def test_check_refuses_a_file_that_exists_and_leaves_it_alone
    File.write(@path, "mine")

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    assert_includes error.message, @path
    assert_equal "mine", File.read(@path)
  end

  # A link to nothing isn't a file that exists, yet creating the key file
  # through it fails.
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

  def test_to_s_is_the_path
    assert_equal @path, key_file.to_s
  end
end
