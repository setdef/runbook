# frozen_string_literal: true

module RepoSetup
  # A repository of a project's owner that the project's releases go to,
  # beside its own: the Homebrew tap or the Scoop bucket. `channel` is the word
  # for it in a project file and in `cutter connect`, `kind` is what Homebrew
  # or Scoop calls such a repository, and `repository` is the name that
  # setdef/Cutter's job uses unless the job names another
  # (https://github.com/setdef/Cutter/blob/trunk/docs/reference/cli.md#homebrew).
  PackageRepository = Data.define(:channel, :kind, :repository)

  class PackageRepository
    # Homebrew's formulas go to a tap.
    HOMEBREW = new(channel: "homebrew", kind: "tap", repository: "homebrew-tap")
    # Scoop's manifests go to a bucket.
    SCOOP = new(channel: "scoop", kind: "bucket", repository: "scoop-bucket")
    # Every one.
    ALL = [HOMEBREW, SCOOP].freeze
  end
end
