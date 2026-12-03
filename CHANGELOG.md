# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `github/new_repo_setup/new_repo_setup.rb`: turns on immutable releases for every repository, so nobody can change a published release's assets or move its tag. For an account that isn't an admin of the repository, which GitHub won't tell whether the setting is on, it says under "To do" that the setting wasn't checked.
- `github/audit/audit.rb`: reports immutable releases that are off as drift, and says under "To do" when the account may not read the setting.
- `github/new_repo_setup/new_repo_setup.rb`: gives every repository two tag rulesets. Under "Release tags", no one may update or delete a version tag (`v` and a digit, such as `v1.2.3`), and Cutter's release workflow may still create one. Under "Release 1.0.0", only the repository admin role may create, update, or delete `v1.0.0`. Both rulesets also cover a tag with a package prefix, such as `ferro-url/v1.0.0`, in a repository that holds several packages. A tag such as `vendor-2` is not a version tag, so the rulesets leave it free. For an account that GitHub won't let list the rulesets, it says under "To do" that they weren't checked. It creates a missing one, replaces one that differs, and changes no ruleset under another name.
- `github/audit/audit.rb`: reports a missing or differing tag ruleset as drift, and says under "To do" when the account may not list the rulesets.
- `github/register_app/register_app.rb`: registers the GitHub App that setdef/Cutter uses in an organization, through GitHub's App manifest flow in your browser, with write access to Contents and Workflows, private to the organization, and no webhook. It saves the App's private key to the file given with `--key-file`, which must not exist yet. It creates that file before it opens your browser, so a folder it can't write to stops it before anything is registered, and removes the empty file when the run stops before a key is written. It offers to open the page where you install the App on the repositories that use it. `--org` (default `setdef`), `--name` (default "Cutter for ORG"), and `--dry-run`, which contacts no one and opens nothing.

### Changed

- `github/new_repo_setup/new_repo_setup.rb`: for a repository with a tag of 1.0.0 or later, creates the `stable` branch at the newest release tag's commit when it is missing, and fast-forwards it to that commit when it is behind, before it makes `stable` the default branch. It never moves `stable` any other way: a `stable` branch that has diverged from the release is left as it is, with a "To do" line, and the default branch stays as it is. A repository set up by an earlier version needs one run.
- `github/audit/audit.rb`: reports a missing, lagging, or diverged `stable` branch as drift.

[Unreleased]: https://github.com/setdef/runbook/commits/trunk
