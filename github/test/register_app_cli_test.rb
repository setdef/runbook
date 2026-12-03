# frozen_string_literal: true

require_relative "test_helper"
require_relative "fake_http"

class RegisterAppCliTest < Minitest::Test
  STATE = "the-state"
  CODE = "a180b1a3d263c81bc6441d7b990bae27d4c10679"
  PEM = "-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n"
  ANSWER = JSON.generate("id" => 123_456, "slug" => "cutter-for-setdef", "name" => "Cutter for setdef",
                         "html_url" => "https://github.com/apps/cutter-for-setdef", "pem" => PEM,
                         "client_secret" => "CLIENT-SECRET", "webhook_secret" => "WEBHOOK-SECRET")
  INSTALL = "https://github.com/apps/cutter-for-setdef/installations/new"
  ADDRESS = "https://github.com/organizations/setdef/settings/apps?code=#{CODE}&state=#{STATE}"
  # The steps of GitHub's "Managing private keys for GitHub Apps", under "Generating private keys".
  NEW_KEY_STEPS = "in the upper-right corner of any page, click your profile picture, then Your organizations, then Settings to the " \
                  "right of the organization; in the left sidebar, click Developer settings, then GitHub Apps; next to the App, " \
                  "click Edit; in the left sidebar, click Credentials, then Key pairs; click New key."

  # Stands in for RepoSetup::Opener: keeps each target, and the page's text
  # while the page exists.
  class FakeOpener
    attr_reader :targets, :pages

    def initialize(failure: nil)
      @failure = failure
      @targets = []
      @pages = []
    end

    def command = ["open"]

    def call(target)
      @targets << target
      @pages << File.read(target) if File.file?(target)
      raise RepoSetup::Opener::Failed, @failure if @failure
    end
  end

  def setup
    @home = Dir.mktmpdir
    @tmp = File.join(@home, "tmp")
    Dir.mkdir(@tmp)
    @key = File.join(@home, "cutter.pem")
    @out = StringIO.new
    @err = StringIO.new
    @opener = FakeOpener.new
    @http = FakeHttp.answering(201, ANSWER)
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  # `typed` is what the person types, a line each: Enter, the address, Enter.
  def run_cli(*argv, typed: ["", ADDRESS, ""], windows: false, opener: @opener, http: @http,
              input: StringIO.new(typed.map { |line| "#{line}\n" }.join))
    RepoSetup::RegisterAppCli.new(argv, help: "HELP TEXT\n", home: @home, cwd: @home, out: @out, err: @err, input: input,
                                        opener: opener, http: http, new_state: -> { STATE }, tmpdir: @tmp,
                                        windows: windows).run
  end

  def all_output = @out.string + @err.string

  def test_registers_the_app_saves_its_key_and_reports_it
    assert_equal 0, run_cli("--key-file", @key)

    assert_equal PEM, File.binread(@key)
    assert_includes @out.string, "Changed: registered the GitHub App Cutter for setdef in setdef: ID 123456, slug cutter-for-setdef, " \
                                 "https://github.com/apps/cutter-for-setdef"
    assert_includes @out.string, "Changed: wrote its private key to #{@key}"
    assert_includes @out.string, "To do: install the App on the repositories that use it, and on no others: #{INSTALL}"
  end

  def test_opens_a_page_that_posts_the_manifest_with_the_state
    run_cli("--key-file", @key)

    page = @opener.targets.first
    assert_equal File.join(@tmp, File.basename(File.dirname(page)), "register_app.html"), page
    assert_includes @opener.pages.first, "https://github.com/organizations/setdef/settings/apps/new?state=#{STATE}"
    assert_includes @opener.pages.first, "Cutter for setdef"
  end

  def test_removes_the_page_once_the_address_is_in
    run_cli("--key-file", @key)

    assert_empty Dir.children(@tmp)
  end

  def test_says_what_will_happen_and_waits_for_enter_before_opening
    run_cli("--key-file", @key, typed: [])

    assert_includes @err.string, "Press Enter to open your browser"
    assert_includes @err.string, File.join(@tmp, "")
    assert_empty @opener.targets
  end

  def test_stopping_before_the_browser_opens_registers_nothing
    assert_equal 1, run_cli("--key-file", @key, typed: [])

    assert_empty @http.requests
    refute File.exist?(@key)
    assert_empty Dir.children(@tmp)
  end

  def test_exchanges_the_code_from_the_pasted_address
    run_cli("--key-file", @key)

    assert_equal "/app-manifests/#{CODE}/conversions", @http.requests.fetch(0).first.path
  end

  def test_asks_again_when_the_address_is_wrong
    assert_equal 0, run_cli("--key-file", @key, typed: ["", "https://github.com/organizations/setdef/settings/apps?code=#{CODE}&state=other", ADDRESS, ""])

    assert_includes @err.string, "another state"
    assert_equal 1, @http.requests.size
  end

  def test_a_blank_line_at_the_address_prompt_asks_again_and_says_how_to_stop
    assert_equal 0, run_cli("--key-file", @key, typed: ["", "", "   ", ADDRESS, ""])

    assert_equal 3, @err.string.scan("Paste the address your browser shows after you create the App:").size
    assert_includes @err.string, "end the input to stop (Ctrl-D, or Ctrl-Z then Enter on Windows)"
    assert_equal 1, @http.requests.size
  end

  def test_the_end_of_input_at_the_address_prompt_registers_nothing_and_says_where_a_created_app_would_be
    assert_equal 1, run_cli("--key-file", @key, typed: [""])

    assert_empty @http.requests
    assert_includes @err.string, "generate one on GitHub: #{NEW_KEY_STEPS}"
    assert_empty Dir.children(@tmp)
  end

  def test_offers_to_open_the_installation_page
    run_cli("--key-file", @key)

    assert_equal INSTALL, @opener.targets.last
    assert_includes @err.string, "Press Enter to open the installation page"
  end

  def test_leaves_the_installation_page_closed_when_the_person_types_nothing_more
    assert_equal 0, run_cli("--key-file", @key, typed: ["", ADDRESS])

    assert_equal 1, @opener.targets.size
  end

  def test_when_the_browser_cannot_open_says_to_open_the_page_by_hand
    assert_equal 0, run_cli("--key-file", @key, opener: FakeOpener.new(failure: "xdg-open: No such file or directory"))

    assert_includes @err.string, "xdg-open: No such file or directory"
    assert_includes @err.string, "open #{INSTALL}"
  end

  def test_never_prints_the_code_or_any_secret
    run_cli("--key-file", @key, typed: ["", "https://github.com/x?code=#{CODE}&state=other", ADDRESS, ""])

    [CODE, "MIIE", "CLIENT-SECRET", "WEBHOOK-SECRET"].each { |secret| refute_includes all_output, secret }
    assert_includes @err.string, "About to ask GitHub for the App's ID and private key: POST https://api.github.com/app-manifests/CODE/conversions"
  end

  def test_takes_the_organization_and_the_name
    run_cli("--org", "widgets", "--name", "Widget CI", "--key-file", @key)

    assert_includes @opener.pages.first, "https://github.com/organizations/widgets/settings/apps/new"
    assert_includes @opener.pages.first, "Widget CI"
  end

  def test_names_the_app_for_another_organization_by_default
    run_cli("--org", "widgets", "--key-file", @key)

    assert_includes @opener.pages.first, "Cutter for widgets"
  end

  def test_a_failed_exchange_exits_with_1_and_writes_no_key
    http = FakeHttp.answering(404, JSON.generate("message" => "Not Found"))

    assert_equal 1, run_cli("--key-file", @key, http: http)

    assert_includes @err.string, "Not Found"
    refute File.exist?(@key)
  end

  def test_every_way_the_exchange_can_fail_says_github_may_have_created_the_app_and_how_to_generate_a_key
    {
      "an answer that is not 201" => FakeHttp.answering(404, JSON.generate("message" => "Not Found")),
      "no answer" => FakeHttp.new(error: RepoSetup::HttpPost::Failed.new("Net::ReadTimeout")),
      "an answer that is not JSON" => FakeHttp.answering(201, "<html>"),
      "an answer without the key" => FakeHttp.answering(201, JSON.generate("id" => 1, "slug" => "x", "name" => "x", "html_url" => "x"))
    }.each do |failure, http|
      @err.truncate(0)
      @err.rewind

      assert_equal 1, run_cli("--key-file", @key, http: http), failure
      assert_includes @err.string, "GitHub may already have created the App Cutter for setdef, and the script has no key for it. " \
                                   "If it did, generate one on GitHub: #{NEW_KEY_STEPS}", failure
    end
  end

  def test_stopping_before_the_address_does_not_say_github_may_have_created_the_app
    run_cli("--key-file", @key, typed: [])

    refute_includes @err.string, "may already have created"
  end

  def test_creates_the_key_file_before_the_browser_opens_and_keeps_it_with_the_key_in_it
    seen = []
    key = @key
    @opener.define_singleton_method(:call) do |target|
      seen << [File.file?(key), File.size(key)] if target.end_with?(".html")
      super(target)
    end

    run_cli("--key-file", @key)

    assert_equal [[true, 0]], seen
    assert_equal PEM, File.binread(@key)
  end

  def test_removes_the_empty_key_file_when_the_run_stops_before_a_key_is_written
    stops = {
      "no Enter" => { typed: [] },
      "no address" => { typed: [""] },
      "a failed exchange" => { http: FakeHttp.answering(404, JSON.generate("message" => "Not Found")) }
    }
    stops.each do |stop, options|
      assert_equal 1, run_cli("--key-file", @key, **options), stop
      refute File.exist?(@key), stop
    end
  end

  def test_ctrl_c_removes_the_empty_key_file_and_the_page
    input = StringIO.new("\n")
    input.define_singleton_method(:gets) { |*args| super(*args) || raise(Interrupt) }

    assert_raises(Interrupt) { run_cli("--key-file", @key, input: input) }

    refute File.exist?(@key)
    assert_empty Dir.children(@tmp)
  end

  # Windows won't let another program move or delete a file the script holds
  # open, so the replacement is set up directly, as in KeyFileTest: the
  # handle is on one file, and the path holds another. Releasing it, as the
  # end of a run does, must leave that other file alone.
  def test_removes_only_the_file_it_made
    made = File.join(@home, "made.pem")
    handle = File.open(made, RepoSetup::KeyFile::FLAGS, RepoSetup::KeyFile::MODE)
    File.write(@key, "someone else's key")

    RepoSetup::KeyFile::Reserved.new(@key, handle, err: @err).release

    assert File.exist?(@key), "removed a file it did not make"
    assert_equal "someone else's key", File.read(@key)
    assert_empty @err.string
  end

  def test_a_key_file_that_cannot_be_created_exits_with_2_before_opening_or_registering_anything
    assert_equal 2, run_cli("--key-file", File.join(@home, "k" * 300))

    assert_includes @err.string, "could not create"
    assert_empty @opener.targets
    assert_empty @http.requests
    assert_empty Dir.children(@tmp)
  end

  def test_refuses_a_key_file_that_exists_before_opening_anything
    File.write(@key, "mine")

    assert_equal 2, run_cli("--key-file", @key)

    assert_empty @opener.targets
    assert_empty @http.requests
    assert_equal "mine", File.read(@key)
  end

  def test_an_empty_key_file_exits_with_2_and_says_an_earlier_run_that_was_stopped_may_have_left_it
    File.write(@key, "")

    assert_equal 2, run_cli("--key-file", @key)

    assert_includes @err.string, "may be left over from an earlier run that was stopped: delete it if it holds nothing"
    assert_empty @opener.targets
    assert_empty @http.requests
    assert File.exist?(@key)
  end

  def test_needs_a_key_file
    assert_equal 2, run_cli

    assert_includes @err.string, "--key-file"
    assert_empty @opener.targets
  end

  def test_takes_a_relative_key_file_from_the_current_folder_and_a_tilde_from_home
    assert_equal 0, run_cli("--key-file", "cutter.pem")
    assert File.exist?(@key)

    @out = StringIO.new
    assert_equal 0, run_cli("--key-file", "~/other.pem")
    assert File.exist?(File.join(@home, "other.pem"))
  end

  def test_refuses_a_name_github_would_refuse_before_opening_anything
    assert_equal 2, run_cli("--name", "x" * 35, "--key-file", @key)

    assert_includes @err.string, "34"
    assert_empty @opener.targets
  end

  def test_refuses_arguments_it_does_not_take
    assert_equal 2, run_cli("--key-file", @key, "extra")

    assert_includes @err.string, "Run with --help for usage."
  end

  def test_prints_the_help
    assert_equal 0, run_cli("--help")

    assert_equal "HELP TEXT\n", @out.string
  end

  def test_on_windows_says_where_to_keep_the_key_file
    run_cli("--key-file", @key, windows: true)

    assert_includes @out.string, "To do: this script can't make #{@key} readable by you alone on Windows"
  end

  def test_elsewhere_says_nothing_about_windows
    run_cli("--key-file", @key)

    refute_includes @out.string, "Windows"
  end

  def test_a_dry_run_shows_the_manifest_and_the_steps_and_changes_nothing
    assert_equal 0, run_cli("--dry-run", "--key-file", @key, typed: [])

    assert_includes @out.string, "Would write a page that posts this manifest to " \
                                 "https://github.com/organizations/setdef/settings/apps/new?state=STATE:"
    assert_includes @out.string, %("workflows": "write")
    assert_includes @out.string, "Would run: open PAGE"
    assert_includes @out.string, "Would run: POST https://api.github.com/app-manifests/CODE/conversions"
    assert_includes @out.string, "Would change: wrote its private key to #{@key}"
    assert_includes @out.string, "https://github.com/apps/SLUG/installations/new"
    assert_empty @opener.targets
    assert_empty @http.requests
    assert_empty Dir.children(@tmp)
    refute File.exist?(@key)
  end

  def test_a_dry_run_checks_the_key_file_too
    File.write(@key, "mine")

    assert_equal 2, run_cli("-n", "--key-file", @key)
  end
end
