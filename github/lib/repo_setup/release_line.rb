# frozen_string_literal: true

module RepoSetup
  # Which branch a repository's releases come from, judged by its tags. Before
  # 1.0.0, a release is a tag on trunk, so trunk is the default branch. From
  # 1.0.0 on, releases come from stable, so stable is. A tag counts only when
  # it is exactly a version, `vX.Y.Z` or `X.Y.Z`: 1.0.0 isn't cut until its
  # release is, so `v1.0.0-beta.1` doesn't count.
  class ReleaseLine
    TRUNK = "trunk"
    STABLE = "stable"
    VERSION = /\Av?(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)\z/

    def initialize(tags:)
      @tags = tags
    end

    # The earliest version tag of 1.0.0 or later, or nil when there is none.
    def release_tag
      @tags.select { |tag| (match = VERSION.match(tag)) && match[:major].to_i >= 1 }.min_by { |tag| numbers(tag) }
    end

    def released? = !release_tag.nil?

    def default_branch = released? ? STABLE : TRUNK

    private

    def numbers(tag) = VERSION.match(tag).values_at(:major, :minor, :patch).map(&:to_i)
  end
end
