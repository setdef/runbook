# frozen_string_literal: true

require_relative "test_helper"
require_relative "fake_http"
require_relative "fake_op"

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
    @op = FakeOp.new
    @config = File.join(@home, "github.yml")
    site("file" => @key)
  end

  # Writes the site file, with `app_key` as its app_key entry, or none when nil.
  def site(app_key)
    File.write(@config, YAML.dump({ "collaborators" => {}, "app_key" => app_key }.compact))
  end

  def teardown
    FileUtils.remove_entry(@home)
  end

  # `typed` is what the person types, a line each: Enter, the address, Enter.
  # A line may be a lambda, which runs when the script reads that line and
  # returns it, for what the person does before they type it.
  # Each run reads the site file `config` names with --config, or, when it is
  # nil, the default site file, default.yml in @home.
  def run_cli(*argv, config: @config, typed: ["", ADDRESS, ""], windows: false, opener: @opener, http: @http, op: @op,
              input: typing(typed))
    argv = ["--config", config, *argv] if config
    RepoSetup::RegisterAppCli.new(argv, help: "HELP TEXT\n", default_config: File.join(@home, "default.yml"), home: @home,
                                        cwd: @home, out: @out, err: @err, input: input, opener: opener, http: http,
                                        op: ->(command) { op.tap { @op_command = command } }, new_state: -> { STATE },
                                        tmpdir: @tmp, windows: windows).run
  end

  def all_output = @out.string + @err.string

  # Standard input that gives `lines` a line at a time, as the person types them.
  def typing(lines)
    queue = lines.dup
    StringIO.new.tap do |input|
      input.define_singleton_method(:gets) do |*|
        line = queue.shift
        line = line.call if line.respond_to?(:call)
        line && "#{line}\n"
      end
    end
  end

  # An opener that signs `op` out as the browser opens, as 1Password does
  # when its approval lapses while the person is in the browser.
  def signing_out_on_open(op)
    @opener.tap { |opener| opener.define_singleton_method(:call) { |target| super(target).tap { op.signed_in = false } } }
  end

  def test_registers_the_app_saves_its_key_and_reports_it
    assert_equal 0, run_cli

    assert_equal PEM, File.binread(@key)
    assert_includes @out.string, "Changed: registered the GitHub App Cutter for setdef in setdef: ID 123456, slug cutter-for-setdef, " \
                                 "https://github.com/apps/cutter-for-setdef"
    assert_includes @out.string, "Changed: wrote its private key to #{@key}"
    assert_includes @out.string, "To do: install the App on the repositories that use it, and on no others: #{INSTALL}"
  end

  def test_opens_a_page_that_posts_the_manifest_with_the_state
    run_cli

    page = @opener.targets.first
    assert_equal File.join(@tmp, File.basename(File.dirname(page)), "register_app.html"), page
    assert_includes @opener.pages.first, "https://github.com/organizations/setdef/settings/apps/new?state=#{STATE}"
    assert_includes @opener.pages.first, "Cutter for setdef"
  end

  def test_removes_the_page_once_the_address_is_in
    run_cli

    assert_empty Dir.children(@tmp)
  end

  def test_says_what_will_happen_and_waits_for_enter_before_opening
    run_cli(typed: [])

    assert_includes @err.string, "Press Enter to open your browser"
    assert_includes @err.string, File.join(@tmp, "")
    assert_empty @opener.targets
  end

  def test_stopping_before_the_browser_opens_registers_nothing
    assert_equal 1, run_cli(typed: [])

    assert_empty @http.requests
    refute File.exist?(@key)
    assert_empty Dir.children(@tmp)
  end

  def test_exchanges_the_code_from_the_pasted_address
    run_cli

    assert_equal "/app-manifests/#{CODE}/conversions", @http.requests.fetch(0).first.path
  end

  def test_asks_again_when_the_address_is_wrong
    assert_equal 0, run_cli(typed: ["", "https://github.com/organizations/setdef/settings/apps?code=#{CODE}&state=other", ADDRESS, ""])

    assert_includes @err.string, "another state"
    assert_equal 1, @http.requests.size
  end

  def test_a_blank_line_at_the_address_prompt_asks_again_and_says_how_to_stop
    assert_equal 0, run_cli(typed: ["", "", "   ", ADDRESS, ""])

    assert_equal 3, @err.string.scan("Paste the address your browser shows after you create the App:").size
    assert_includes @err.string, "end the input to stop (Ctrl-D, or Ctrl-Z then Enter on Windows)"
    assert_equal 1, @http.requests.size
  end

  def test_the_end_of_input_at_the_address_prompt_registers_nothing_and_says_where_a_created_app_would_be
    assert_equal 1, run_cli(typed: [""])

    assert_empty @http.requests
    assert_includes @err.string, "generate one on GitHub: #{NEW_KEY_STEPS}"
    assert_empty Dir.children(@tmp)
  end

  def test_offers_to_open_the_installation_page
    run_cli

    assert_equal INSTALL, @opener.targets.last
    assert_includes @err.string, "Press Enter to open the installation page"
  end

  def test_leaves_the_installation_page_closed_when_the_person_types_nothing_more
    assert_equal 0, run_cli(typed: ["", ADDRESS])

    assert_equal 1, @opener.targets.size
  end

  def test_when_the_browser_cannot_open_says_to_open_the_page_by_hand
    assert_equal 0, run_cli(opener: FakeOpener.new(failure: "xdg-open: No such file or directory"))

    assert_includes @err.string, "xdg-open: No such file or directory"
    assert_includes @err.string, "open #{INSTALL}"
  end

  def test_never_prints_the_code_or_any_secret
    run_cli(typed: ["", "https://github.com/x?code=#{CODE}&state=other", ADDRESS, ""])

    [CODE, "MIIE", "CLIENT-SECRET", "WEBHOOK-SECRET"].each { |secret| refute_includes all_output, secret }
    assert_includes @err.string, "About to ask GitHub for the App's ID and private key: POST https://api.github.com/app-manifests/CODE/conversions"
  end

  def test_takes_the_organization_and_the_name
    run_cli("--org", "widgets", "--name", "Widget CI")

    assert_includes @opener.pages.first, "https://github.com/organizations/widgets/settings/apps/new"
    assert_includes @opener.pages.first, "Widget CI"
  end

  def test_names_the_app_for_another_organization_by_default
    run_cli("--org", "widgets")

    assert_includes @opener.pages.first, "Cutter for widgets"
  end

  def test_a_failed_exchange_exits_with_1_and_writes_no_key
    http = FakeHttp.answering(404, JSON.generate("message" => "Not Found"))

    assert_equal 1, run_cli(http: http)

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

      assert_equal 1, run_cli(http: http), failure
      assert_includes @err.string, "GitHub may already have created the App Cutter for setdef, and the script has no key for it. " \
                                   "If it did, generate one on GitHub: #{NEW_KEY_STEPS}", failure
    end
  end

  def test_stopping_before_the_address_does_not_say_github_may_have_created_the_app
    run_cli(typed: [])

    refute_includes @err.string, "may already have created"
  end

  def test_creates_the_key_file_before_the_browser_opens_and_keeps_it_with_the_key_in_it
    seen = []
    key = @key
    @opener.define_singleton_method(:call) do |target|
      seen << [File.file?(key), File.size(key)] if target.end_with?(".html")
      super(target)
    end

    run_cli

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
      assert_equal 1, run_cli(**options), stop
      refute File.exist?(@key), stop
    end
  end

  def test_ctrl_c_removes_the_empty_key_file_and_the_page
    input = StringIO.new("\n")
    input.define_singleton_method(:gets) { |*args| super(*args) || raise(Interrupt) }

    assert_raises(Interrupt) { run_cli(input: input) }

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
    site("file" => File.join(@home, "k" * 300))

    assert_equal 2, run_cli

    assert_includes @err.string, "could not create"
    assert_empty @opener.targets
    assert_empty @http.requests
    assert_empty Dir.children(@tmp)
  end

  def test_refuses_a_key_file_that_exists_before_opening_anything
    File.write(@key, "mine")

    assert_equal 2, run_cli

    assert_empty @opener.targets
    assert_empty @http.requests
    assert_equal "mine", File.read(@key)
  end

  def test_an_empty_key_file_exits_with_2_and_says_an_earlier_run_that_was_stopped_may_have_left_it
    File.write(@key, "")

    assert_equal 2, run_cli

    assert_includes @err.string, "may be left over from an earlier run that was stopped: delete it if it holds nothing"
    assert_empty @opener.targets
    assert_empty @http.requests
    assert File.exist?(@key)
  end

  def test_a_site_file_with_no_app_key_exits_with_2_before_opening_anything_and_says_to_add_it
    site(nil)

    assert_equal 2, run_cli

    assert_includes @err.string, "#{@config} has no app_key: add app_key, with op_reference or file, as github.example.yml shows"
    assert_empty @opener.targets
    assert_empty @op.calls
  end

  def test_a_site_file_that_is_missing_or_wrong_exits_with_2
    assert_equal 2, run_cli(config: File.join(@home, "none.yml"))
    assert_includes @err.string, "github.example.yml"

    site("op_reference" => "op://Private/Cutter/section/key")
    assert_equal 2, run_cli
    assert_includes @err.string, "op://VAULT/ITEM/FIELD"
    assert_empty @opener.targets
  end

  def test_reads_the_site_file_from_the_default_place_and_a_relative_config_from_the_current_folder
    assert_equal 2, run_cli("--dry-run", config: nil, typed: [])
    assert_includes @err.string, File.join(@home, "default.yml")

    FileUtils.cp(@config, File.join(@home, "default.yml"))
    assert_equal 0, run_cli("--dry-run", config: nil, typed: [])
    assert_equal 0, run_cli("--dry-run", config: "github.yml", typed: [])
  end

  def test_takes_a_relative_key_file_from_the_current_folder_and_a_tilde_from_home
    site("file" => "cutter.pem")
    assert_equal 0, run_cli
    assert File.exist?(@key)

    @out = StringIO.new
    site("file" => "~/other.pem")
    assert_equal 0, run_cli
    assert File.exist?(File.join(@home, "other.pem"))
  end

  def test_refuses_a_name_github_would_refuse_before_opening_anything
    assert_equal 2, run_cli("--name", "x" * 35)

    assert_includes @err.string, "34"
    assert_empty @opener.targets
  end

  def test_refuses_arguments_it_does_not_take
    assert_equal 2, run_cli("extra")

    assert_includes @err.string, "Run with --help for usage."
  end

  def test_prints_the_help
    assert_equal 0, run_cli("--help")

    assert_equal "HELP TEXT\n", @out.string
  end

  def test_on_windows_says_where_to_keep_the_key_file
    run_cli(windows: true)

    assert_includes @out.string, "To do: this script can't make #{@key} readable by you alone on Windows"
  end

  def test_on_windows_the_site_file_may_hold_a_folder_that_starts_with_a_drive_letter
    File.write(@config, YAML.dump({ "collaborators" => {}, "local_root" => "C:/code", "app_key" => { "file" => @key } }))

    assert_equal 0, run_cli(windows: true)
  end

  def test_elsewhere_a_folder_that_starts_with_a_drive_letter_in_the_site_file_exits_2
    File.write(@config, YAML.dump({ "collaborators" => {}, "local_root" => "C:/code", "app_key" => { "file" => @key } }))

    assert_equal 2, run_cli(windows: false)
    assert_includes @err.string, "local_root must be a folder that starts with / or ~/"
  end

  def test_elsewhere_says_nothing_about_windows
    run_cli

    refute_includes @out.string, "Windows"
  end

  def test_a_dry_run_shows_the_manifest_and_the_steps_and_changes_nothing
    assert_equal 0, run_cli("--dry-run", typed: [])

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

    assert_equal 2, run_cli("-n")
  end

  def use_1password(reference = "op://Private/Cutter for setdef/private key") = site("op_reference" => reference)

  def test_saves_the_key_in_1password_where_op_read_finds_it_unchanged
    use_1password

    assert_equal 0, run_cli

    assert_equal PEM, @op.read("op://Private/Cutter for setdef/private key")
    assert_includes @out.string, "Changed: saved its private key in 1Password as op://Private/Cutter for setdef/private key"
    assert_includes @out.string, "To do: keep the item Cutter for setdef in the 1Password vault Private"
    refute File.exist?(@key)
    [CODE, "MIIE", "CLIENT-SECRET", "WEBHOOK-SECRET"].each { |secret| refute_includes all_output, secret }
  end

  def test_checks_1password_before_the_browser_opens
    use_1password
    seen = []
    op = @op
    @opener.define_singleton_method(:call) do |target|
      seen << op.calls.dup if target.end_with?(".html")
      super(target)
    end

    run_cli

    assert_equal [[%w[vault get Private], ["item", "get", "Cutter for setdef", "--vault", "Private"]]], seen
  end

  def test_asks_1password_again_after_the_address_and_before_asking_github_for_the_key
    use_1password
    op = @op
    seen = []
    @http.define_singleton_method(:call) { |*args| super(*args).tap { seen << op.interactive_calls.dup } }

    assert_equal 0, run_cli

    assert_equal [[%w[vault get Private], %w[vault get Private]]], seen
  end

  def test_when_1password_does_not_answer_before_the_exchange_says_so_and_tries_again_after_enter
    use_1password
    signing_out_on_open(@op)

    assert_equal 0, run_cli(typed: ["", ADDRESS, -> { @op.signed_in = true; "" }, ""])

    assert_includes @err.string, "op vault get Private failed, and op says why above: sign in to 1Password or unlock it. " \
                                 "The script hasn't asked GitHub for the App's private key yet."
    assert_includes @err.string, "Press Enter to try again, or end the input to stop"
    assert_includes @op.terminal.string, "You are not currently signed in"
    assert_equal 1, @http.requests.size
    assert_equal PEM, @op.read("op://Private/Cutter for setdef/private key")
  end

  def test_ending_the_input_while_1password_does_not_answer_asks_github_for_nothing_and_says_how_to_get_a_key
    use_1password
    signing_out_on_open(@op)

    assert_equal 1, run_cli(typed: ["", ADDRESS])

    assert_empty @http.requests
    assert_includes @err.string, "Stopped before asking GitHub for the App's private key. GitHub has created the App " \
                                 "Cutter for setdef, and the script has no key for it: generate one on GitHub: #{NEW_KEY_STEPS}"
    refute(@op.calls.any? { |args| args.include?("create") })
  end

  # A person who waits at the prompt may press Ctrl-C instead of ending the
  # input. The run still ends as Ctrl-C ends it, and says first what it
  # leaves behind on GitHub, as ending the input does.
  def test_ctrl_c_while_1password_does_not_answer_says_how_to_get_a_key
    use_1password
    signing_out_on_open(@op)

    assert_raises(Interrupt) { run_cli(typed: ["", ADDRESS, -> { raise Interrupt }]) }

    assert_empty @http.requests
    assert_includes @err.string, "Stopped before asking GitHub for the App's private key. GitHub has created the App " \
                                 "Cutter for setdef, and the script has no key for it: generate one on GitHub: #{NEW_KEY_STEPS}"
    assert_equal 1, @err.string.scan("Stopped before asking GitHub").size
  end

  # Ctrl-C while op itself runs, such as while it waits for the person to
  # approve it in 1Password, ends the run as Ctrl-C does, and first says what
  # it leaves behind on GitHub.
  def test_ctrl_c_while_op_vault_get_runs_before_the_exchange_says_how_to_get_a_key
    use_1password
    op = @op.interrupt_on("vault", "get", "Private", nth: 2)

    assert_raises(Interrupt) { run_cli(op: op) }

    assert_empty @http.requests
    assert_includes @err.string, "Stopped before asking GitHub for the App's private key. GitHub has created the App " \
                                 "Cutter for setdef, and the script has no key for it: generate one on GitHub: #{NEW_KEY_STEPS}"
  end

  # The messages point at the runbook by the check's name and its section's
  # heading, so the runbook must still have both.
  def test_the_runbook_has_the_section_and_the_line_count_check_that_the_messages_point_at
    runbook = File.read(File.expand_path("../register_app/README.md", __dir__))

    assert_includes runbook, "\n## Register the App\n"
    assert_includes runbook, "op read 'op://Private/Cutter for setdef/private key' | wc -l"
  end

  def stopped_while_saving(reference = "op://Private/Cutter for setdef/private key")
    "Stopped while saving the private key. op may have saved the item before it stopped, so check it before you generate a new " \
      "key. Check that 1Password gives the key back whole: op read '#{reference}' | wc -l. The runbook explains the line-count check " \
      "under Register the App. GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef. If the check prints 1 or fails, " \
      "generate a new key on GitHub: #{NEW_KEY_STEPS}"
  end

  def test_ctrl_c_while_saving_says_op_may_have_saved_the_item_and_to_check_it_before_generating_a_key
    {
      "op item get" => [["item", "get", "Cutter for setdef", "--vault", "Private"], 2],
      "op item create" => [["item", "create", "--vault", "Private", "-"], 1]
    }.each do |command, (args, nth)|
      use_1password
      @err.truncate(0)
      @err.rewind

      assert_raises(Interrupt, command) { run_cli(op: FakeOp.new.interrupt_on(*args, nth: nth)) }

      assert_includes @err.string, stopped_while_saving, command
      refute_includes all_output, "MIIE", command
    end
  end

  def test_ctrl_c_while_op_vault_get_runs_on_a_later_try_of_saving_says_op_may_have_saved_the_item
    use_1password
    op = FakeOp.new(create_errors: ["connection reset by peer"]).interrupt_on("vault", "get", "Private", nth: 3)

    assert_raises(Interrupt) { run_cli(op: op, typed: ["", ADDRESS, ""]) }

    assert_includes @err.string, stopped_while_saving
    assert_equal 0, op.items.size
  end

  def test_an_item_that_exists_vault_that_does_not_or_op_that_is_signed_out_exits_with_2_before_opening_anything
    {
      "an item in the way" => FakeOp.new.with_item("Private", "Cutter for setdef"),
      "no such vault" => FakeOp.new(vaults: ["Shared"]),
      "op signed out" => FakeOp.new(signed_in: false)
    }.each do |what, op|
      use_1password

      assert_equal 2, run_cli(op: op), what
      assert_empty @opener.targets, what
      assert_empty @http.requests, what
      refute(op.calls.any? { |args| args.include?("create") }, what)
    end
  end

  def test_a_failed_save_in_1password_exits_with_1_names_the_app_says_how_to_generate_a_key_and_writes_no_file
    use_1password
    before = Dir.children(@home).sort

    assert_equal 1, run_cli(op: FakeOp.new(create_error: "unable to save the item"), typed: ["", ADDRESS])

    assert_includes @err.string, "could not save the private key in 1Password as op://Private/Cutter for setdef/private key: " \
                                 "[ERROR] 2026/12/02 10:00:00 unable to save the item"
    assert_includes @err.string, "GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef, and keeps no copy " \
                                 "of its private key: generate a new one on GitHub: #{NEW_KEY_STEPS}"
    assert_equal before, Dir.children(@home).sort
    refute_includes all_output, "MIIE"
  end

  def test_when_op_item_create_fails_keeps_the_key_and_saves_it_on_a_later_try
    use_1password
    op = FakeOp.new(create_errors: ["connection reset by peer"])

    assert_equal 0, run_cli(op: op, typed: ["", ADDRESS, "", ""])

    assert_includes @err.string, "could not save the private key in 1Password as op://Private/Cutter for setdef/private key: " \
                                 "[ERROR] 2026/12/02 10:00:00 connection reset by peer. The script still holds the key, in memory " \
                                 "only, and writes it nowhere else."
    assert_includes @err.string, "Press Enter to try again, or end the input to give up (Ctrl-D, or Ctrl-Z then Enter on Windows)."
    assert_equal PEM, op.read("op://Private/Cutter for setdef/private key")
    assert_equal 1, op.items.size
    assert_equal 1, @http.requests.size
    refute_includes all_output, "MIIE"
  end

  def test_a_later_try_lets_op_ask_the_person_to_approve_it_again
    use_1password
    op = FakeOp.new(create_errors: ["authorization timeout"])

    assert_equal 0, run_cli(op: op, typed: ["", ADDRESS, -> { op.signed_in = false; "" }, -> { op.signed_in = true; "" }, ""])

    assert_includes @err.string, "op vault get Private failed, and op says why above: sign in to 1Password or unlock it. The " \
                                 "script still holds the key"
    assert_equal 4, op.interactive_calls.size
    assert_equal PEM, op.read("op://Private/Cutter for setdef/private key")
  end

  def test_ctrl_c_while_op_item_create_fails_names_the_app_and_says_how_to_generate_a_key
    use_1password
    op = FakeOp.new(create_errors: ["connection reset by peer"])

    assert_raises(Interrupt) { run_cli(op: op, typed: ["", ADDRESS, -> { raise Interrupt }]) }

    assert_includes @err.string, "GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef, and keeps no copy " \
                                 "of its private key: generate a new one on GitHub: #{NEW_KEY_STEPS}"
    refute_includes all_output, "MIIE"
  end

  def gave_up_after_failed_create(op, typed: ["", ADDRESS])
    use_1password
    @gave_up = run_cli(op: op, typed: typed)
  end

  def test_giving_up_after_a_failed_create_looks_once_for_the_item_and_when_it_is_missing_says_to_generate_a_new_key
    op = FakeOp.new(create_error: "connection reset by peer")

    assert_equal 1, gave_up_after_failed_create(op)

    assert_equal 3, op.calls.count(["item", "get", "Cutter for setdef", "--vault", "Private"])
    assert_includes @err.string, "About to check whether the vault Private has an item named Cutter for setdef now: " \
                                 "op item get Cutter\\ for\\ setdef --vault Private"
    assert_includes @err.string, "GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef, and keeps no copy " \
                                 "of its private key: generate a new one on GitHub: #{NEW_KEY_STEPS}"
    refute_includes @err.string, "may have saved the key"
  end

  def test_giving_up_after_a_failed_create_that_saved_the_item_says_it_exists_and_to_check_it_before_generating_a_key
    op = FakeOp.new(create_error: "connection reset by peer", saved_anyway: true)

    assert_equal 1, gave_up_after_failed_create(op)

    assert_includes @err.string, "The item for op://Private/Cutter for setdef/private key exists now, so op may have saved the key " \
                                 "after all. Check it before you generate a new key. Check that 1Password gives the key back " \
                                 "whole: op read 'op://Private/Cutter for setdef/private key' | wc -l. The runbook " \
                                 "explains the line-count check under Register the App. GitHub registered the App Cutter for setdef, ID 123456, slug " \
                                 "cutter-for-setdef. If the check prints 1 or fails, generate a new key on GitHub: #{NEW_KEY_STEPS}"
    assert_equal 1, op.items.size
    assert_equal 1, op.calls.count(["item", "create", "--vault", "Private", "-"])
    refute_includes all_output, "MIIE"
  end

  def test_giving_up_after_a_failed_create_when_op_cannot_say_whether_the_item_exists_gives_both_instructions
    op = FakeOp.new(create_error: "connection reset by peer")
    cannot_say = lambda do
      op.define_singleton_method(:get_item) { |*| failed("rate limit exceeded") }
      nil
    end

    assert_equal 1, gave_up_after_failed_create(op, typed: ["", ADDRESS, cannot_say])

    assert_includes @err.string, "The script could not tell whether the vault Private has an item named Cutter for setdef: " \
                                 "[ERROR] 2026/12/02 10:00:00 rate limit exceeded. Check that 1Password gives the key back whole: " \
                                 "op read 'op://Private/Cutter for setdef/private key' | wc -l. The runbook explains " \
                                 "the line-count check under Register the App. GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef, and " \
                                 "keeps no copy of its private key. If there is no item, or the check prints 1 or fails, generate " \
                                 "a new key on GitHub: #{NEW_KEY_STEPS}"
    refute_includes all_output, "MIIE"
  end

  def test_ctrl_c_at_the_prompt_after_a_failed_create_looks_for_the_item_as_ending_the_input_does
    use_1password
    op = FakeOp.new(create_error: "connection reset by peer", saved_anyway: true)

    assert_raises(Interrupt) { run_cli(op: op, typed: ["", ADDRESS, -> { raise Interrupt }]) }

    assert_includes @err.string, "exists now, so op may have saved the key after all. Check it before you generate a new key."
  end

  # The look for the item is an `op` command too, so Ctrl-C there says what it
  # leaves behind, as it does for every other `op` command after the exchange.
  def test_ctrl_c_while_looking_for_the_item_after_giving_up_says_op_may_have_saved_it
    look = ["item", "get", "Cutter for setdef", "--vault", "Private"]
    [["ending the input", ["", ADDRESS]], ["Ctrl-C at the prompt", ["", ADDRESS, -> { raise Interrupt }]]].each do |ending, typed|
      use_1password
      @err.truncate(0)
      @err.rewind
      op = FakeOp.new(create_error: "connection reset by peer").interrupt_on(*look, nth: 3)

      assert_raises(Interrupt, ending) { run_cli(op: op, typed: typed) }

      assert_includes @err.string, stopped_while_saving, ending
      assert_equal 1, @err.string.scan("Stopped while saving").size, ending
      refute_includes all_output, "MIIE", ending
    end
  end

  # An item that someone else made isn't this run's to look after, so with no
  # create of this run failed, giving up looks for nothing.
  def test_giving_up_with_an_item_someone_else_made_looks_for_no_item
    use_1password
    op = @op
    @opener.define_singleton_method(:call) do |target|
      op.with_item("Private", "Cutter for setdef") if target.end_with?(".html")
      super(target)
    end

    assert_equal 1, run_cli(typed: ["", ADDRESS])

    assert_equal 2, op.calls.count(["item", "get", "Cutter for setdef", "--vault", "Private"])
    assert_includes @err.string, "keeps no copy of its private key: generate a new one on GitHub: #{NEW_KEY_STEPS}"
  end

  def test_an_item_that_appears_after_a_failed_create_stops_the_run_and_says_to_check_it_without_a_second_item
    use_1password
    op = FakeOp.new(create_errors: ["connection reset by peer"], saved_anyway: true)

    assert_equal 1, run_cli(op: op, typed: ["", ADDRESS, ""])

    assert_includes @err.string, "so op may have saved the key after all. The script creates no second item. Check that " \
                                 "1Password gives the key back whole: op read 'op://Private/Cutter for setdef/private key' | wc -l. " \
                                 "The runbook explains the line-count check under Register the App."
    assert_includes @err.string, "GitHub registered the App Cutter for setdef, ID 123456, slug cutter-for-setdef. If the check " \
                                 "prints 1 or fails, generate a new key on GitHub: #{NEW_KEY_STEPS}"
    assert_equal 1, op.items.size
    refute_includes all_output, "MIIE"
  end

  def test_a_dry_run_with_1password_runs_only_the_checks_that_read_and_shows_the_save
    use_1password

    assert_equal 0, run_cli("--dry-run", typed: [])

    assert_equal [%w[vault get Private], ["item", "get", "Cutter for setdef", "--vault", "Private"]], @op.calls
    assert_includes @out.string, "Would run: op vault get Private\nWould run: POST https://api.github.com/app-manifests/CODE/conversions\n" \
                                 "Would run: op item create --vault Private -"
    assert_includes @out.string, "Would change: saved its private key in 1Password as op://Private/Cutter for setdef/private key"
    assert_empty @opener.targets
    assert_empty @http.requests
  end

  def test_a_dry_run_with_1password_checks_it_too
    use_1password

    assert_equal 2, run_cli("--dry-run", typed: [], op: FakeOp.new.with_item("Private", "Cutter for setdef"))
  end

  def test_an_item_name_that_starts_with_a_hyphen_exits_with_2_before_running_op
    use_1password("op://Private/-Cutter/private key")

    assert_equal 2, run_cli

    assert_includes @err.string, "op_reference's item starts with -"
    assert_empty @op.calls
    assert_empty @opener.targets
  end

  def test_runs_the_op_command_the_person_gives
    use_1password

    run_cli("--op", "/opt/op --account 'my team'", "--dry-run", typed: [])

    assert_equal ["/opt/op", "--account", "my team"], @op_command
  end

  # With no command, the arguments would start whatever program is named
  # vault or item, and item create would hand it the key.
  def test_refuses_an_op_command_with_no_words_before_running_anything
    use_1password

    ["", "  "].each do |command|
      @op_command = nil

      assert_equal 2, run_cli("--op", command, "--dry-run", typed: []), command.inspect
      assert_includes @err.string, "--op needs a command"
      assert_nil @op_command
      assert_empty @op.calls
    end
  end

  def test_runs_op_by_default
    use_1password

    run_cli("--dry-run", typed: [])

    assert_equal ["op"], @op_command
  end

  def test_a_file_runs_no_op_command
    run_cli

    assert_empty @op.calls
  end
end
