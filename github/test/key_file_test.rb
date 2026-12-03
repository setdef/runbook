# frozen_string_literal: true

require_relative "test_helper"

class KeyFileTest < Minitest::Test
  PEM = "-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n"

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "app.pem")
    @err = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def key_file(path = @path, **ports) = RepoSetup::KeyFile.new(path, err: @err, **ports)

  # A system that refuses to remove a file, such as one whose disk has gone read-only.
  def refusing_to_delete = ->(_path) { raise Errno::EACCES, "refused" }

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

  def test_a_file_has_no_command_to_check_the_key_with
    key_file.reserve { |reserved| assert_nil reserved.key_check }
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

  def test_an_error_while_removing_the_empty_file_is_said_on_err_and_does_not_end_a_run_that_had_no_error
    assert_nil key_file(delete: refusing_to_delete).reserve { nil }

    assert_includes @err.string, "could not remove the empty file at #{@path}: Permission denied"
    assert_equal 1, @err.string.scan(@path).size, "names the file once"
    assert_equal "", File.binread(@path)
  end

  def test_an_error_while_removing_the_empty_file_does_not_hide_an_interrupt
    assert_raises(Interrupt) { key_file(delete: refusing_to_delete).reserve { raise Interrupt } }

    assert_includes @err.string, "could not remove the empty file at #{@path}"
  end

  def test_an_error_while_removing_the_empty_file_does_not_hide_the_error_that_ended_the_run
    error = assert_raises(RepoSetup::CommandFailed) do
      key_file(delete: refusing_to_delete).reserve { raise RepoSetup::CommandFailed, "GitHub refused the code" }
    end

    assert_equal "GitHub refused the code", error.message
    assert_includes @err.string, "could not remove the empty file at #{@path}"
  end

  def test_removing_the_empty_file_says_nothing_when_it_works
    key_file.reserve { nil }

    assert_empty @err.string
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

    assert_raises(RepoSetup::UsageError, RepoSetup::KeyNotSaved) do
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

    error = assert_raises(RepoSetup::KeyNotSaved) { reserved.write(PEM) }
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

    error = assert_raises(RepoSetup::KeyNotSaved) { reserved.write(PEM) }
    reserved.release

    refute_includes error.message, "MIIE"
    assert_includes error.message, "could not write the private key to #{@path}: another program replaced the file"
    assert_equal "mine", File.read(@path)
    assert_equal "", File.binread(File.join(@dir, "made.pem"))
  end

  # Stands in for the handle `reserve` holds, so that a test can see the order
  # of what is done to it. `path_after_write` is where `File.identical?` finds
  # the file once the key is written, as if another program had replaced it
  # (Windows won't let it be moved while the script holds it open).
  class RecordingHandle
    attr_reader :calls

    def initialize(file, path_after_write: file.path)
      @file = file
      @path_after_write = path_after_write
      @calls = []
      @written = false
    end

    def to_path = @written ? @path_after_write : @file.path

    def write(pem)
      @calls << :write
      @written = true
      @file.write(pem)
    end

    def flush = @calls << :flush
    def fsync = @calls << :fsync

    def close
      @calls << :close
      @file.close
    end
  end

  def handle_at_the_path(**options) = RecordingHandle.new(File.open(@path, RepoSetup::KeyFile::FLAGS, 0o600), **options)

  def test_write_makes_the_key_durable_before_it_closes_the_file
    handle = handle_at_the_path
    reserved = RepoSetup::KeyFile::Reserved.new(@path, handle)

    reserved.write(PEM)

    assert_equal %i[write flush fsync close], handle.calls
    assert_equal PEM, File.binread(@path)
  end

  def test_a_file_put_in_its_place_while_the_key_is_written_gets_the_not_written_failure_and_is_left_alone
    other = File.join(@dir, "other.pem")
    File.write(other, "mine")
    handle = handle_at_the_path(path_after_write: other)
    reserved = RepoSetup::KeyFile::Reserved.new(@path, handle)

    error = assert_raises(RepoSetup::KeyNotSaved) { reserved.write(PEM) }
    reserved.release

    assert_includes error.message, "could not write the private key to #{@path}: another program replaced the file"
    refute_includes error.message, "MIIE"
    assert_equal "mine", File.read(other)
  end

  def test_a_failed_write_says_so_without_printing_the_key_and_release_removes_the_file
    file = File.open(@path, File::WRONLY | File::CREAT | File::EXCL)
    path = @path
    file.define_singleton_method(:write) { |*| raise Errno::ENOSPC, path }
    reserved = RepoSetup::KeyFile::Reserved.new(@path, file)

    error = assert_raises(RepoSetup::KeyNotSaved) { reserved.write(PEM) }
    reserved.release

    refute_includes error.message, "MIIE"
    assert_includes error.message, "could not write the private key to #{@path}: No space left on device"
    assert_equal 1, error.message.scan(@path).size, "names the file once"
    assert_empty Dir.children(@dir)
  end

  # Ruby keeps the bytes it could not flush, so closing the file tries again
  # and raises the same error, after it has closed the file.
  def test_a_close_that_fails_again_does_not_hide_the_not_written_failure_and_the_file_is_removed
    file = File.open(@path, RepoSetup::KeyFile::FLAGS, 0o600)
    file.define_singleton_method(:flush) { raise Errno::ENOSPC }
    file.define_singleton_method(:close) do
      super()
      raise Errno::ENOSPC
    end
    reserved = RepoSetup::KeyFile::Reserved.new(@path, file)

    error = assert_raises(RepoSetup::KeyNotSaved) { reserved.write(PEM) }
    reserved.release

    assert_includes error.message, "No space left on device"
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

  # A run killed with SIGKILL can't remove the empty file it reserved.
  def test_check_says_an_empty_file_may_be_left_over_from_a_run_that_was_stopped
    File.write(@path, "")

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    assert_includes error.message, "#{@path} exists: give a file that doesn't, so no key is overwritten"
    assert_includes error.message, "may be left over from an earlier run that was stopped: delete it if it holds nothing"
    assert File.exist?(@path)
  end

  def test_check_says_nothing_of_an_earlier_run_when_the_file_holds_something
    File.write(@path, "mine")

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    refute_includes error.message, "earlier run"
  end

  def test_check_says_nothing_of_an_earlier_run_when_a_folder_is_in_the_way
    Dir.mkdir(@path)

    error = assert_raises(RepoSetup::UsageError) { key_file.check }

    refute_includes error.message, "earlier run"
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
