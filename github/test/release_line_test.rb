# frozen_string_literal: true

require_relative "test_helper"

class ReleaseLineTest < Minitest::Test
  def test_a_repository_with_no_tags_is_before_1_0_0_and_wants_trunk
    line = RepoSetup::ReleaseLine.new(tags: [])

    refute_predicate line, :released?
    assert_equal "trunk", line.default_branch
  end

  def test_a_tag_of_1_0_0_or_later_with_or_without_the_v_means_stable
    [%w[v1.0.0], %w[1.0.0], %w[v0.9.0 v2.3.1], %w[10.0.0]].each do |tags|
      line = RepoSetup::ReleaseLine.new(tags: tags)

      assert_predicate line, :released?, tags.inspect
      assert_equal "stable", line.default_branch
    end
  end

  def test_names_the_tag_that_put_the_repository_on_the_release_line
    line = RepoSetup::ReleaseLine.new(tags: %w[v0.9.0 v1.2.0 v2.0.0])

    assert_equal "v1.2.0", line.release_tag
  end

  def test_a_prerelease_or_a_version_before_1_0_0_or_a_tag_that_is_not_a_version_does_not_count
    tags = %w[v0.1.0 0.9.9 v1.0.0-beta.1 v1.0.0-rc.1 1.0.0+build v1 v1.0 latest nightly-1.0.0]
    line = RepoSetup::ReleaseLine.new(tags: tags)

    refute_predicate line, :released?
    assert_equal "trunk", line.default_branch
    assert_nil line.release_tag
  end

  def test_names_the_newest_release_tag_by_its_numbers_not_by_its_text
    line = RepoSetup::ReleaseLine.new(tags: %w[v1.2.0 v1.10.0 v1.9.3 v0.99.0 v2.0.0-rc.1 latest])

    assert_equal "v1.10.0", line.newest_release_tag
  end

  def test_names_no_newest_release_tag_before_1_0_0
    assert_nil RepoSetup::ReleaseLine.new(tags: %w[v0.9.0 v1.0.0-beta.1]).newest_release_tag
  end
end
