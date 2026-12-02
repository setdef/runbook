# frozen_string_literal: true

require_relative "test_helper"

# GitHub matches a ref pattern with File.fnmatch and File::FNM_PATHNAME
# (https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository#using-fnmatch-syntax).
class TagRulesetsPatternsTest < Minitest::Test
  def matches?(ruleset_name, tag)
    wanted = RepoSetup::TagRulesets::WANTED.find { |ruleset| ruleset.name == ruleset_name }
    wanted.tags.any? { |pattern| File.fnmatch(pattern, "refs/tags/#{tag}", File::FNM_PATHNAME) }
  end

  def test_release_tags_match_every_version_tag_with_or_without_a_package_prefix
    %w[v1.2.3 ferro-url/v1.2.3 a/b/v1.2.3 v1.0.0-rc.1 invoice/v2.0.0-rc.1].each do |tag|
      assert matches?("Release tags", tag), tag
    end
  end

  def test_release_tags_match_no_tag_that_is_not_a_version_tag
    %w[release-1 stable x/release-1 x/y].each { |tag| refute matches?("Release tags", tag), tag }
  end

  def test_release_tags_match_no_tag_that_only_begins_with_v
    %w[vendor-2 tools/vendor-2 a/b/vendor-2 v v/x x/v].each { |tag| refute matches?("Release tags", tag), tag }
  end

  def test_release_1_0_0_matches_exactly_version_1_0_0_with_or_without_a_package_prefix
    %w[v1.0.0 invoice/v1.0.0 ferro-url/v1.0.0 a/b/v1.0.0].each { |tag| assert matches?("Release 1.0.0", tag), tag }
  end

  def test_release_1_0_0_matches_no_other_version
    %w[v1.0.0-rc.1 x/v1.0.0.1 x/v1.0.0-rc.1 v1.0.1 v2.0.0 xv1.0.0].each { |tag| refute matches?("Release 1.0.0", tag), tag }
  end
end
