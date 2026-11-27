# Checking repositories for drift

Check every setdef repository against the settings the new-repository runbook sets, and report each difference. Run `github/audit/audit.rb` to do it. It changes nothing.

GitHub never reports that a repository's settings have changed, so run this from time to time. A real case turned up this way: one repository's issue creation policy was `ALL` while its siblings' was `COLLABORATORS_ONLY`, and nothing had said so.

## Before you start

- The GitHub CLI, `gh`, signed in to an account that can read each repository's settings and collaborators. A read-only automation account works, and the audit does not refuse an account that `github.yml` lists below `admin`, because it never creates a repository.
- Ruby 3.2 or later. It uses only the standard library.
- The site config `github/github.yml` and one project file per repository in `projects/`, as [Setting up a new repository](../new_repo_setup/README.md) describes them.

## Run the script

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
ruby github/audit/audit.rb
```
<!-- SPDX-SnippetEnd -->

It checks every `projects/*.yml`. Name project files to check only those:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
ruby github/audit/audit.rb projects/crosslint.yml
```
<!-- SPDX-SnippetEnd -->

For each repository it prints either `ORG/NAME: nothing has drifted.` or the repository's name followed by one line for each difference:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```text
setdef/widget
  Would change: turned the wiki off
  Would change: limited who can open issues to collaborators
  To do: carol has the role write, which github.yml doesn't list. ...
```
<!-- SPDX-SnippetEnd -->

"Would change" is what the new-repository script would change, and running that script with the same project file fixes it. A "To do" line is a difference the script leaves to you, such as a collaborator that `github.yml` doesn't list, which the script never removes.

It exits with 0 when nothing has drifted, 1 when something has or a command fails, and 2 for bad usage or a bad config or project file. `ruby github/audit/audit.rb --help` prints the manual.

## What it checks

It runs the new-repository script's comparison, with every write replaced by nothing, so the two scripts cannot disagree about what is correct. For each repository:

- The repository exists, and its visibility matches the project file.
- The wiki and Projects are off. Pull requests are off when the project file has a `forum` part, and Discussions are off with it and on without it. Pull requests on a project without a `forum` part are not drift.
- Only collaborators can open issues.
- The default branch is `trunk` when a `trunk` branch exists.
- Each collaborator in `github.yml` has the listed role, and no one else holds a role on the repository itself. The account that runs the audit isn't reported. A listed account with an open invitation for the right role is no drift, and the audit adds a "To do" line that it hasn't accepted. Only an account with admin rights can list invitations, so another account sees none, and the audit then reports the role as differing. The audit reads one page of up to 100 direct collaborators.
- The local folder that `github.yml` gives for the repository (`local_folders`, or `ORG/NAME` under `local_root`), when it exists on the computer that runs the audit and is a Git repository: its branch is `trunk`. A branch other than `trunk` is drift, and the audit adds a "To do" line with the command that renames it (`git -C PATH branch -m OLD trunk`). A folder that doesn't exist on this computer is no drift, since the audit may run where the project was never cloned. A repository with no folder in `github.yml` is not checked, and the audit prints "not checked: no local folder in github.yml" under it.

It changes no local folder, and it does not ask the forum. Use the forum runbook's script for the forum.

## Afterward

- Fix a difference by running the new-repository script on that project file, except for the "To do" lines, which need you. Run the rename command in a local folder's "To do" line yourself.
- Add a project file to `projects/` for each new repository, so that the audit covers it.
