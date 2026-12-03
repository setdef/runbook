# frozen_string_literal: true

require_relative "test_helper"

class AppRegistrationTest < Minitest::Test
  APP = RepoSetup::RegisteredApp.new(id: 123_456, slug: "cutter-for-setdef", name: "Cutter for setdef",
                                     html_url: "https://github.com/apps/cutter-for-setdef", pem: "PEM")

  # A key file whose key can't be stored.
  class FullDisk
    def to_s = "KEY"
    def reserve = yield(self)
    def write(_pem) = raise(RepoSetup::KeyFile::NotWritten, "could not write the private key to KEY: No space left on device")
  end

  def registration(key_file)
    RepoSetup::AppRegistration.new(
      manifest: RepoSetup::AppManifest.new(org: "setdef"), key_file: key_file,
      terminal: RepoSetup::Terminal.new(input: StringIO.new("\nhttps://github.com/x?code=CODE&state=STATE\n"), output: @err),
      opener: ->(_target) {}, conversion: ->(_code) { APP }, report: RepoSetup::Report.new(dry_run: false),
      out: @out, new_state: -> { "STATE" }, tmpdir: @tmp, windows: false
    )
  end

  def setup
    @tmp = Dir.mktmpdir
    @out = StringIO.new
    @err = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def test_a_key_that_cannot_be_written_names_the_app_and_says_how_to_generate_a_new_key
    error = assert_raises(RepoSetup::CommandFailed) { registration(FullDisk.new).call }

    assert_includes error.message, "could not write the private key to KEY: No space left on device"
    assert_includes error.message, "GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef"
    assert_includes error.message, "generate a new one #{RepoSetup::AppRegistration::NEW_KEY_STEPS}"
    assert_empty @out.string
  end
end
