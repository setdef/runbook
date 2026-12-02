# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- `github/new_repo_setup/new_repo_setup.rb`: for a repository with a tag of 1.0.0 or later, creates the `stable` branch at the newest release tag's commit when it is missing, and fast-forwards it to that commit when it is behind, before it makes `stable` the default branch. It never moves `stable` any other way: a `stable` branch that has diverged from the release is left as it is, with a "To do" line, and the default branch stays as it is. A repository set up by an earlier version needs one run.
- `github/audit/audit.rb`: reports a missing, lagging, or diverged `stable` branch as drift.

[Unreleased]: https://github.com/setdef/runbook/commits/trunk
