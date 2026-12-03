# frozen_string_literal: true

require_relative "test_helper"

class OpReferenceTest < Minitest::Test
  def test_names_the_vault_the_item_and_the_field
    reference = RepoSetup::OpReference.parse("op://Private/Cutter for setdef/private key")

    assert_equal ["Private", "Cutter for setdef", "private key"], [reference.vault, reference.item, reference.field]
    assert_equal "op://Private/Cutter for setdef/private key", reference.to_s
  end

  def test_takes_the_characters_1password_takes_in_a_name
    assert_equal "a-b_c.d 1", RepoSetup::OpReference.parse("op://a-b_c.d 1/i/f").vault
  end

  # op takes an argument that starts with - for an option, and - alone for
  # its standard input, and the vault and the item are arguments to op.
  def test_refuses_a_name_that_starts_with_a_hyphen_and_says_why
    { "op://-/I/F" => "vault", "op://--vault x/I/F" => "vault", "op://V/-I/F" => "item", "op://V/I/-" => "field" }.each do |text, part|
      error = assert_raises(RepoSetup::OpReference::Invalid, text) { RepoSetup::OpReference.parse(text) }

      assert_includes error.message, "op_reference's #{part} starts with -. op reads an argument that starts with - as an " \
                                     "option, and - alone as its standard input, so the script takes no name that starts " \
                                     "with -: give the #{part} a name that starts with a letter, a digit, _, or .", text
    end
  end

  def test_takes_a_hyphen_inside_a_name
    assert_equal "a-b", RepoSetup::OpReference.parse("op://a-b/i-/f-").vault
  end

  def test_refuses_a_reference_that_is_not_a_vault_an_item_and_a_field
    ["op://V/I", "op://V/I/S/F", "op://V//F", "op:///I/F", "op://V/I/F/", "op://V/I/F?attribute=otp", "op://V/I/a:b",
     "op://V/I/kéy", "VAULT/ITEM/FIELD"].each do |text|
      error = assert_raises(RepoSetup::OpReference::Invalid, text) { RepoSetup::OpReference.parse(text) }

      assert_includes error.message, "op://VAULT/ITEM/FIELD", text
    end
  end
end
