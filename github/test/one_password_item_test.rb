# frozen_string_literal: true

require_relative "test_helper"
require_relative "fake_op"

class OnePasswordItemTest < Minitest::Test
  PEM = "-----BEGIN RSA PRIVATE KEY-----\nMIIEpAIBAAKCAQEA\nq0LWcVb7Xz==\n-----END RSA PRIVATE KEY-----\n"
  APP = RepoSetup::RegisteredApp.new(id: 123_456, slug: "cutter-for-setdef", name: "Cutter for setdef",
                                     html_url: "https://github.com/apps/cutter-for-setdef", pem: PEM)
  REFERENCE = "op://Private/Cutter for setdef/private key"

  def setup
    @log = StringIO.new
    @op = FakeOp.new
  end

  def item(reference = REFERENCE, op: @op) = RepoSetup::OnePasswordItem.new(RepoSetup::OpReference.parse(reference), op: op, log: @log)

  def save(store = item) = store.reserve { |reserved| reserved.save(APP) }

  def test_saves_the_key_where_op_read_finds_it_unchanged
    save

    assert_equal PEM, @op.read(REFERENCE)
  end

  def test_the_key_is_a_concealed_field_and_the_app_id_and_page_are_fields_beside_it
    save

    fields = @op.item("Private", "Cutter for setdef").fetch("fields").to_h { |field| [field["label"], field.slice("type", "value")] }
    assert_equal({ "private key" => { "type" => "CONCEALED", "value" => PEM },
                   "App ID" => { "type" => "STRING", "value" => "123456" },
                   "App page" => { "type" => "URL", "value" => "https://github.com/apps/cutter-for-setdef" } }, fields)
  end

  def test_the_item_is_a_secure_note_titled_with_the_item_name
    save

    assert_equal %w[SECURE_NOTE Cutter\ for\ setdef], @op.item("Private", "Cutter for setdef").values_at("category", "title")
  end

  def test_sends_the_key_on_standard_input_never_in_an_argument
    save

    create = @op.calls.index(["item", "create", "--vault", "Private", "-"])
    assert create, "ran op item create"
    assert_includes @op.inputs[create], "MIIEpAIBAAKCAQEA"
    @op.calls.flatten.each { |arg| refute_includes arg, "MIIE" }
  end

  def test_checks_the_vault_and_the_item_before_it_yields
    item.reserve { assert_equal [%w[vault get Private], ["item", "get", "Cutter for setdef", "--vault", "Private"]], @op.calls }
  end

  def test_says_what_it_is_about_to_do_without_the_key
    save

    assert_equal <<~TEXT, @log.string
      About to check that 1Password has the vault Private: op vault get Private
      About to check that the vault Private has no item named Cutter for setdef: op item get Cutter\\ for\\ setdef --vault Private
      About to save the App's private key in 1Password as #{REFERENCE}: op item create --vault Private -
    TEXT
  end

  # 1Password may ask the person to sign in or unlock it, and op's prompt
  # has to reach them. The script reads op's words only where it has to.
  def test_lets_op_speak_to_the_person_when_it_checks_the_vault_and_reads_ops_words_about_the_item
    item.check

    assert_equal [%w[vault get Private]], @op.interactive_calls
    assert_equal 2, @op.calls.size
  end

  def test_check_runs_no_command_that_writes
    item.check

    assert_equal 2, @op.calls.size
    refute(@op.calls.any? { |args| args.include?("create") })
  end

  def test_refuses_an_item_that_exists_and_leaves_it_alone
    @op.with_item("Private", "cutter for SETDEF")

    error = assert_raises(RepoSetup::UsageError) { item.reserve { flunk "yielded" } }

    assert_equal "1Password's vault Private already has an item named Cutter for setdef: give op_reference an item that " \
                 "doesn't exist, so no key is overwritten", error.message
    assert_equal 1, @op.items.size
  end

  def test_refuses_an_item_title_that_several_items_have
    @op.with_item("Private", "Cutter for setdef").with_item("Private", "Cutter for setdef")

    error = assert_raises(RepoSetup::UsageError) { item.check }

    assert_includes error.message, "already has an item named Cutter for setdef"
  end

  def test_refuses_a_vault_that_does_not_exist_and_lets_op_say_why
    error = assert_raises(RepoSetup::UsageError) { item("op://Shared/Cutter/key").check }

    assert_equal "op vault get Shared failed, and op says why above: install the 1Password CLI, op, sign in to 1Password " \
                 "or unlock it, or give op_reference a vault that exists, and run the script again", error.message
    assert_includes @op.terminal.string, %("Shared" isn't a vault)
    assert_equal 1, @op.calls.size
  end

  def test_refuses_when_op_is_not_signed_in_and_lets_op_say_so
    op = FakeOp.new(signed_in: false)

    error = assert_raises(RepoSetup::UsageError) { item(op: op).check }

    assert_includes error.message, "op vault get Private failed, and op says why above"
    assert_includes op.terminal.string, "You are not currently signed in"
  end

  # When op can't start, or runs past its time limit, op says nothing, and
  # the script says what happened.
  def test_refuses_when_op_cannot_start_and_says_why
    op = FakeOp.new
    op.define_singleton_method(:interactive) { |*| RepoSetup::OpCommand::Result.new(success: false, error: "op: No such file or directory\n") }

    error = assert_raises(RepoSetup::UsageError) { item(op: op).check }

    assert_includes error.message, "op vault get Private failed: op: No such file or directory: install the 1Password CLI"
  end

  def test_refuses_when_op_cannot_say_whether_the_item_exists
    op = FakeOp.new
    op.define_singleton_method(:get_item) { |*| failed("rate limit exceeded") }

    error = assert_raises(RepoSetup::UsageError) { item(op: op).check }

    assert_includes error.message, "could not tell whether the vault Private has an item named Cutter for setdef"
    assert_includes error.message, "rate limit exceeded"
  end

  def test_refuses_a_field_named_like_the_fields_beside_it
    ["app id", "App page", "NOTESPLAIN"].each do |field|
      error = assert_raises(RepoSetup::UsageError) { item("op://Private/Cutter/#{field}").check }

      assert_includes error.message, "App ID, App page, notesPlain"
      assert_empty @op.calls
    end
  end

  def test_a_failed_create_says_so_with_ops_message_and_never_the_key
    op = FakeOp.new(create_error: "unable to save the item: rate limit exceeded")

    error = assert_raises(RepoSetup::KeyNotSaved) { save(item(op: op)) }

    assert_equal "could not save the private key in 1Password as #{REFERENCE}: [ERROR] 2026/12/02 10:00:00 unable to save " \
                 "the item: rate limit exceeded", error.message
  end

  def test_a_failed_create_whose_message_holds_part_of_the_key_leaves_the_message_out
    op = FakeOp.new(create_error: "invalid value near MIIEpAIBAAKCAQEA")

    error = assert_raises(RepoSetup::KeyNotSaved) { save(item(op: op)) }

    refute_includes error.message, "MIIE"
    assert_includes error.message, "op's message held part of the key, so it isn't shown"
  end

  def test_reports_where_the_key_is_and_to_keep_it
    store = item

    assert_equal "saved its private key in 1Password as #{REFERENCE}", store.saved
    assert_equal ["keep the item Cutter for setdef in the 1Password vault Private until each repository that uses the App " \
                  "has the key: GitHub keeps no copy of the private key"], store.keeping
    assert_equal REFERENCE, store.to_s
  end
end
