# frozen_string_literal: true

require_relative "test_helper"

class RepositoryNameTest < Minitest::Test
  def test_splits_the_org_and_the_name
    name = RepoSetup::RepositoryName.parse("setdef/widget")

    assert_equal "setdef", name.owner
    assert_equal "widget", name.name
    assert_equal "setdef/widget", name.to_s
    assert_equal "git@github.com:setdef/widget.git", name.ssh_url
  end

  def test_recognizes_its_own_repository_in_every_form_of_a_remote_address
    name = RepoSetup::RepositoryName.parse("setdef/Widget")

    ["https://github.com/setdef/Widget", "https://github.com/setdef/Widget.git", "git@github.com:setdef/Widget",
     "git@github.com:setdef/Widget.git", "ssh://git@github.com/setdef/Widget", "ssh://git@github.com/setdef/Widget.git",
     "git@github.com:SetDef/widget.git", "HTTPS://GitHub.com/SETDEF/WIDGET"].each do |url|
      assert name.remote?(url), url
    end
  end

  def test_does_not_recognize_another_repository_or_host
    name = RepoSetup::RepositoryName.parse("setdef/widget")

    ["https://github.com/setdef/gadget.git", "git@github.com:other/widget.git", "https://example.com/setdef/widget.git",
     "git@example.com:setdef/widget.git", "https://github.com/setdef/widget/extra", "/some/path", ""].each do |url|
      refute name.remote?(url), url
    end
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
