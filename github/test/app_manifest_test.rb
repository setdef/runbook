# frozen_string_literal: true

require_relative "test_helper"

class AppManifestTest < Minitest::Test
  def manifest(**options) = RepoSetup::AppManifest.new(**options)

  def test_names_the_app_cutter_for_the_organization_by_default
    assert_equal "Cutter for setdef", manifest(org: "setdef").name
  end

  def test_takes_another_name
    assert_equal "Widget CI", manifest(org: "setdef", name: "Widget CI").name
  end

  def test_asks_for_write_access_to_contents_and_workflows_only_with_no_webhook
    fields = manifest(org: "setdef").fields

    assert_equal({ contents: "write", workflows: "write" }, fields[:default_permissions])
    assert_equal false, fields[:public]
    assert_equal "https://github.com/setdef", fields[:url]
    assert_equal "https://github.com/organizations/setdef/settings/apps", fields[:redirect_url]
    refute_includes fields.keys, :hook_attributes
    refute_includes fields.keys, :default_events
  end

  def test_json_holds_the_fields
    assert_equal manifest(org: "setdef").fields.transform_keys(&:to_s).merge("default_permissions" => { "contents" => "write", "workflows" => "write" }),
                 JSON.parse(manifest(org: "setdef").to_json)
  end

  def test_the_form_posts_to_the_organizations_new_app_page_with_the_state
    assert_equal "https://github.com/organizations/setdef/settings/apps/new?state=abc-123_x",
                 manifest(org: "setdef").form_action("abc-123_x")
  end

  def test_refuses_a_name_longer_than_github_takes
    error = assert_raises(RepoSetup::UsageError) { manifest(org: "setdef", name: "x" * 35) }

    assert_includes error.message, "34"
    assert manifest(org: "setdef", name: "x" * 34)
  end

  def test_the_default_name_for_a_long_organization_name_says_to_pass_one
    error = assert_raises(RepoSetup::UsageError) { manifest(org: "a-very-long-organization-name") }

    assert_includes error.message, "--name"
  end

  def test_refuses_an_empty_name
    assert_raises(RepoSetup::UsageError) { manifest(org: "setdef", name: " ") }
  end

  def test_refuses_an_organization_that_is_not_letters_digits_and_hyphens
    ["", "set/def", "setdef?x=1", "set def", "../setdef"].each do |org|
      assert_raises(RepoSetup::UsageError, org) { manifest(org: org) }
    end
  end
end
