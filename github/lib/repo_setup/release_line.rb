# frozen_string_literal: true

module RepoSetup
  # Which branch is a repository's default branch, judged by its tags. Releases
  # are tags on trunk. Before 1.0.0, the latest work is what people use, so
  # trunk is the default branch. From 1.0.0 on, stable is, a branch that points
  # at the latest release, so the repository's front page shows the release
  # people install. A tag counts only when it is exactly a version, `vX.Y.Z` or
  # `X.Y.Z`: 1.0.0 isn't cut until its release is, so `v1.0.0-beta.1` doesn't
  # count.
  class ReleaseLine
    # The name of the branch the default branch is before 1.0.0.
    TRUNK = "trunk"
    # The name of the branch the default branch is from 1.0.0 on.
    STABLE = "stable"
    # A tag that is exactly a version: `vX.Y.Z` or `X.Y.Z`, with `major`, `minor`, and `patch`
    # captured.
    VERSION = /\Av?(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)\z/

    def initialize(tags:)
      @tags = tags
    end

    # The earliest version tag of 1.0.0 or later, or nil when there is none.
    def release_tag
      release_tags.min_by { |tag| numbers(tag) }
    end

    # The version tag of 1.0.0 or later with the highest version, or nil when
    # there is none. `v1.10.0` is newer than `v1.9.0`.
    def newest_release_tag = release_tags.max_by { |tag| numbers(tag) }

    def released? = !release_tag.nil?

    def default_branch = released? ? STABLE : TRUNK

    private

    def release_tags = @tags.select { |tag| (match = VERSION.match(tag)) && match[:major].to_i >= 1 }

    def numbers(tag) = VERSION.match(tag).values_at(:major, :minor, :patch).map(&:to_i)
  end
end
