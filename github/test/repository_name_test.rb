# frozen_string_literal: true

require_relative "test_helper"

class RepositoryNameTest < Minitest::Test
  def test_splits_the_org_and_the_name
    name = RepoSetup::RepositoryName.parse("setdef/widget")

    assert_equal "setdef", name.owner
    assert_equal "widget", name.name
    assert_equal "setdef/widget", name.to_s
    assert_equal "https://github.com/setdef/widget.git", name.https_url
  end

  def test_accepts_dots_dashes_and_underscores
    assert_equal "my-org/my_repo.rb", RepoSetup::RepositoryName.parse("my-org/my_repo.rb").to_s
  end

  def test_rejects_a_name_without_an_org_or_with_extra_parts_or_with_spaces
    ["widget", "setdef/", "/widget", "a/b/c", "setdef/wid get", ""].each do |bad|
      assert_raises(RepoSetup::UsageError, bad) { RepoSetup::RepositoryName.parse(bad) }
    end
  end
end
