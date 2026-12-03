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
- `github/register_app/register_app.rb`: registers the GitHub App that setdef/Cutter uses in an organization, through GitHub's App manifest flow in your browser, with write access to Contents and Workflows, private to the organization, and no webhook. It saves the App's private key where `app_key` in the site file, `github/github.yml` or the file given with `--config`, says: with `op_reference: op://VAULT/ITEM/FIELD`, in a new 1Password item ITEM in the vault VAULT, as the field FIELD, which `op read` reads; with `file: PATH`, in a new file. It never overwrites an item or a file, and refuses a vault, item, or field name that starts with `-`, which `op` reads as an option. Before it opens your browser, it checks that `op` works, that the vault exists, and that the item or file doesn't, and stops with exit status 2 when one of them fails. `op vault get` writes to your terminal, so that a prompt to sign in or unlock 1Password reaches you. After you paste the address, and before it asks GitHub for the key, it runs `op vault get` again, and while that fails, it waits for you to sign in or unlock 1Password and press Enter. When `op item create` fails, it keeps the key in memory, writes it nowhere else, and tries again each time you press Enter, checking first that the item is still missing; when the item exists after a failed try, it creates no second one and says to check it. It sends the key to `op` on standard input, never in an argument, and never prints it. It offers to open the page where you install the App on the repositories that use it. `--org` (default `setdef`), `--name` (default "Cutter for ORG"), `--op` to run another command in place of `op`, and `--dry-run`, which sends nothing to GitHub, opens nothing, and runs only the `op` commands that read.

### Changed

- `forum/new_project_setup/new_project_setup.rb`: on Windows, reads an API key from a `file` in the site file whatever the file's mode, and prints a warning on standard error that says to keep the file in a folder under your user folder. Before, it refused every key file there, because Ruby on Windows reports the same mode for every file. On any other system, it still refuses a key file that its group or other users can read.
- `github/new_repo_setup/new_repo_setup.rb`, `github/audit/audit.rb`, and `github/register_app/register_app.rb`: on Windows, a folder in the site file, `local_folders` or `local_root`, may start with a drive letter, a colon, and `/` or `\`, such as `C:/Users/you/code`. Before, the scripts refused it and exited with status 2. On any other system, a folder still starts with `/` or `~/`.
- `github/new_repo_setup/new_repo_setup.rb`: for a repository with a tag of 1.0.0 or later, creates the `stable` branch at the newest release tag's commit when it is missing, and fast-forwards it to that commit when it is behind, before it makes `stable` the default branch. It never moves `stable` any other way: a `stable` branch that has diverged from the release is left as it is, with a "To do" line, and the default branch stays as it is. A repository set up by an earlier version needs one run.
- `github/audit/audit.rb`: reports a missing, lagging, or diverged `stable` branch as drift.

- `github/new_repo_setup/new_repo_setup.rb`: tells a repository that a personal account owns from an organization's, by the `owner.type` GitHub gives. On a personal account's repository, where GitHub gives the owner admin and every collaborator push, it adds an account listed as `push` with no `permission` field, which GitHub takes only on an organization's repository, and for any other role it sends nothing and says why under "To do". It doesn't report the owner as an account the site file leaves out.
- `github/audit/audit.rb`: on a personal account's repository, reports a listed role other than `push`, or `admin` for the owner, as drift, and doesn't report the owner as an account the site file leaves out.

### Fixed

- `github/new_repo_setup/new_repo_setup.rb`: a dry run for a personal account's repository that doesn't exist yet no longer says it would add the owner as a collaborator when `github.yml` lists them as `admin`. It says the owner is admin, as the real run finds.
- `github/new_repo_setup/new_repo_setup.rb` and `github/audit/audit.rb`: report an account that GitHub gives no role, an empty `role_name` in its answer for a private repository, as "was none". Before, the line read "(was )".
- `github/new_repo_setup/new_repo_setup.rb`: for a repository with no branches yet, the "To do" line that says to push `trunk` says that GitHub makes the first branch pushed its default branch, and that the next run checks it. Before, it gave the default branch that GitHub names before the first push, such as `main`, as though it needed fixing.
- `github/new_repo_setup/new_repo_setup.rb`: refuses an account that the site file lists below `admin` only when the run would create the repository. A dry run and a run on a repository that exists go ahead with any account, and the dry run says under "To do" where a real run would stop. Before, it refused every such run, though only creating a repository makes the account its admin.
- `github/new_repo_setup/new_repo_setup.rb` and `github/audit/audit.rb`: a "To do" line that says to run the new-repository script again gives the `--config`, `--path`, and `--gh` you gave, each path made absolute. Before, it left them out, so the command it printed read `github/github.yml` and the folder that file lists.

[Unreleased]: https://github.com/setdef/runbook/commits/trunk
