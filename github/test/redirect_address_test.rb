# frozen_string_literal: true

require_relative "test_helper"

class RedirectAddressTest < Minitest::Test
  STATE = "the-state"
  SECRET = "a180b1a3d263c81bc6441d7b990bae27d4c10679"

  def code(text) = RepoSetup::RedirectAddress.new(STATE).code(text)

  def test_takes_the_code_from_the_address_github_sends_the_browser_to
    assert_equal SECRET, code("https://github.com/organizations/setdef/settings/apps?code=#{SECRET}&state=#{STATE}")
  end

  def test_takes_the_parameters_in_any_order_and_ignores_spaces_around_the_address
    assert_equal SECRET, code("  https://github.com/organizations/setdef/settings/apps?state=#{STATE}&code=#{SECRET}\n")
  end

  def test_refuses_another_state_without_printing_the_code
    error = assert_raises(RepoSetup::RedirectAddress::Refused) do
      code("https://github.com/organizations/setdef/settings/apps?code=#{SECRET}&state=other")
    end

    assert_includes error.message, "state"
    refute_includes error.message, SECRET
  end

  def test_refuses_an_address_with_no_state
    assert_raises(RepoSetup::RedirectAddress::Refused) { code("https://github.com/organizations/setdef/settings/apps?code=#{SECRET}") }
  end

  def test_refuses_an_address_with_no_code
    error = assert_raises(RepoSetup::RedirectAddress::Refused) { code("https://github.com/organizations/setdef/settings/apps?state=#{STATE}") }

    assert_includes error.message, "code"
  end

  def test_refuses_an_address_whose_code_is_empty
    error = assert_raises(RepoSetup::RedirectAddress::Refused) do
      code("https://github.com/organizations/setdef/settings/apps?code=&state=#{STATE}")
    end

    assert_includes error.message, "code"
  end

  def test_refuses_an_address_off_github
    ["http://github.com/x?code=#{SECRET}&state=#{STATE}", "https://example.com/x?code=#{SECRET}&state=#{STATE}"].each do |text|
      error = assert_raises(RepoSetup::RedirectAddress::Refused) { code(text) }

      refute_includes error.message, SECRET
    end
  end

  def test_refuses_what_is_no_address_without_echoing_it
    error = assert_raises(RepoSetup::RedirectAddress::Refused) { code("not an address #{SECRET} ^") }

    refute_includes error.message, SECRET
    assert_raises(RepoSetup::RedirectAddress::Refused) { code("") }
  end
end
