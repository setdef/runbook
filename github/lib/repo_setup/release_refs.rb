# frozen_string_literal: true

module RepoSetup
  # The name patterns of the refs that setdef/Cutter releases from, in the
  # syntax GitHub matches them in, Ruby's `File.fnmatch` with
  # `File::FNM_PATHNAME`: `*` matches no `/`, and `**/` matches any number of
  # folders, none included. A repository that holds several packages names
  # each package's tags and release branches with a prefix, such as
  # `ferro-url/v1.0.0`, so every pattern allows a prefix. The tag rulesets
  # and the release environment's deployment rules read them here, so the
  # two never drift apart.
  module ReleaseRefs
    # A version tag: `v` and a digit, such as `v1.2.3` or `ferro-url/v1.2.3`.
    # A tag such as `vendor-2` is none.
    VERSION_TAG = "**/v[0-9]*"
    # The tag of 1.0.0, the one release a person makes.
    FIRST_RELEASE_TAG = "**/v1.0.0"
    # A release branch, such as `release/1.0`, or a package's, such as
    # `invoice/release/1.0`, which Cutter's release workflow runs on as it
    # does on trunk.
    RELEASE_BRANCH = "**/release/*"

    # The full ref of a tag `pattern`, as a ruleset names it.
    def self.tag_ref(pattern) = "refs/tags/#{pattern}"
  end
end
