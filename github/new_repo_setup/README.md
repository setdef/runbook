# Setting up a new repository

Give each new setdef repository the same settings, on GitHub and on your computer: no wiki, no Projects, only collaborators can open issues, `trunk` as the default branch, the same collaborators in the same roles, and a local folder with `origin` set. Two settings depend on whether the project has a category on the forum: pull requests and Discussions. Run `github/new_repo_setup/new_repo_setup.rb` to do it, or follow the commands under "What the script does" to do it by hand.

The examples use a project named `widget` in the organization `setdef`, with the folder `~/Developer/setdef/widget`, which `github.yml` lists under `local_folders`.

## Who runs it

A person runs it, signed in to `gh` with their account. GitHub makes whoever creates a repository its admin, so an automation account that creates a repository becomes its admin. The script gives such an account the role `github.yml` lists for it, which is lower, and that happens only after a person has created the repository.

The script checks this first. It runs `gh api user --jq .login`, and when that account is one that `github.yml` lists with a role below `admin`, it creates and changes nothing, prints this on standard error, and exits with 2:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```text
gh is signed in as widget-bot, which github.yml lists as maintain. GitHub makes whoever creates a repository its admin, so sign in with a person's account (gh auth login) to run this.
Run with --help for usage.
```
<!-- SPDX-SnippetEnd -->

The check runs in a dry run too. The comparison ignores case, since GitHub account names do.

## Before you start

- The GitHub CLI, `gh`, logged in as a person who can create repositories in the organization and has admin access to them. The script runs `gh`, and each repository setting needs that access.
- Ruby 3.2 or later for the script. It uses only the standard library, so there is nothing to install.
- Git 2.28 or later, for `git init -b`.
- `curl`, when the project has a forum category. The script uses it to ask the forum about the category.
- A project file, `projects/NAME.yml`, shared with the other runbooks.

## The files

The script reads two files and writes neither.

`projects/widget.yml` describes the project. This runbook reads its `github` part, and its `forum` part only to see whether there is one and what its `slug` is. The forum runbook reads the `forum` part ([Setting up a project's category on a Discourse forum](../../forum/new_project_setup/README.md)).

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```yaml
github:
  repository: setdef/widget
  visibility: public
  description: A widget   # optional
forum:                    # leave out when the project has no forum category
  slug: widget
  name: Widget
  # ...the rest is the forum runbook's
```
<!-- SPDX-SnippetEnd -->

`github/github.yml` is the site config, which differs between sites and is private to them. Copy `github/github.example.yml` to `github/github.yml` (Git ignores it) and edit it:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```yaml
collaborators:
  SOME-ACCOUNT: maintain
forum_url: https://forum.example.com   # optional
local_folders:                         # where this computer keeps its clones
  setdef/widget: ~/Developer/setdef/widget
local_root: ~/Developer                # optional: ORG/NAME under it, for a repository not listed
```
<!-- SPDX-SnippetEnd -->

`collaborators` maps each account to a role: one of GitHub's repository roles `pull`, `triage`, `push`, `maintain`, or `admin` ([Repository roles for an organization](https://docs.github.com/en/organizations/managing-user-access-to-your-organizations-repositories/managing-repository-roles/repository-roles-for-an-organization)). `forum_url` is the forum's address, with no path. `local_folders` maps a repository to the folder of its clone on this computer, and `local_root`, when given, holds `ORG/NAME` for each repository that `local_folders` doesn't list. A path starts with `/` or `~/`. `github.yml` is the only place the repository holds a folder, because the layout differs from one computer to the next.

### Two settings that follow from the project file

A project with a `forum` part takes its patches and questions on the forum, so:

- Pull requests are off, since patches arrive by email at the category. Without a `forum` part the script leaves pull requests as they are and prints a "To do" line that says so.
- Discussions are off, since questions go to the forum, and two places for them would split the answers. Without a `forum` part, Discussions are on, because the script limits issue creation to collaborators, and people who can't open issues need somewhere to ask.

Both settings follow from the project file and never from what the forum has now. A project's category may not exist yet when you run this runbook, and either order of the two runbooks ends in the same state. See [Setting up a new project](../../new_project/README.md).

## Run the script

1. Print the commands, and change nothing:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb --dry-run projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run runs the commands that only read, and prints each command that would change something, after the words "Would run". It lists the changes it would make, worded as "Would change".

2. Run it:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   The script says on standard error what it is about to run before each command that changes something. It prints a report on standard output: a line for each setting that is already right, a line for each change, "Nothing to change." when there was none, and a "To do" line for each thing it leaves to you.

3. Make the first commit in `~/Developer/setdef/widget`, then push `trunk`:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   git push -u origin trunk
   ```
   <!-- SPDX-SnippetEnd -->

4. Run the script again. A new repository has no branches, so the first run could not make `trunk` its default branch, and said so. Now `trunk` exists, and the second run makes it the default.

The script can run again at any time. It creates only what is missing and sends only the settings and roles that differ, so on an existing repository it applies the settings and creates nothing. An existing repository keeps its visibility: when it differs from the project file, the report says so and leaves it, since making a repository public is hard to undo.

| Option | What it does |
| --- | --- |
| `--config FILE` | The site config. The default is `github/github.yml`. |
| `--path DIR` | The local folder. Without it, the folder `github.yml` gives for the repository. The script stops with exit status 2, before it changes anything, when there is neither. |
| `--gh COMMAND` | Run another command in place of `gh`, such as `--gh "gh-other"`. It must take the same arguments as `gh`. |
| `-n`, `--dry-run` | Change nothing. |

`ruby github/new_repo_setup/new_repo_setup.rb --help` prints the script's manual. It exits with 0 on success, 1 when a command fails or `origin` points at another repository (the script leaves `origin` alone), and 2 for bad usage, no local folder (no `--path`, and none in `github.yml`), a bad config or project file, or a `gh` signed in as an account that `github.yml` lists below `admin`.

When the local folder already holds a Git repository, the script leaves its branch and history alone. It checks `origin`, and it checks the branch with `git -C PATH branch --show-current`. A branch other than `trunk` gets a "To do" line with the rename command, which you run yourself:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```text
To do: /Users/you/Developer/setdef/widget is on the branch main, not trunk. Rename it: git -C /Users/you/Developer/setdef/widget branch -m main trunk
```
<!-- SPDX-SnippetEnd -->

The script runs `git init -b trunk` only when the folder has no `.git`.

### Why this order

The script runs the steps in the order of "What the script does", for these reasons:

1. The sign-in check comes first, so a refused run changes nothing.
2. The repository is created before anything that needs it.
3. Roles come after the settings, so a failed setting stops the script before it invites anyone.
4. Roles come before the local folder, so that a local problem, such as an `origin` that points elsewhere, doesn't stop the roles from being set.
5. The forum check comes last, since it only reports.

## What the script does

Each step is one `gh`, `git`, or `curl` command. The script runs them as argument arrays, without a shell.

### 1. Check who is signed in

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api user --jq .login
```
<!-- SPDX-SnippetEnd -->

The script stops with exit status 2 when the login is an account that `github.yml` lists with a role below `admin` (see "Who runs it").

### 2. Create the repository

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh repo create setdef/widget --public --description "A widget"
```
<!-- SPDX-SnippetEnd -->

`gh repo create` takes `--public`, `--private`, or `--internal`, and `--description`. It gives the repository the default branch name that the account or organization has configured, and no branches until the first push ([`gh repo create`](https://cli.github.com/manual/gh_repo_create)).

### 3. Turn off the wiki, Projects, and, with a forum category, pull requests

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api -X PATCH repos/setdef/widget \
  -F has_wiki=false -F has_projects=false -F has_pull_requests=false
```
<!-- SPDX-SnippetEnd -->

The script sends `has_pull_requests=false` only when the project file has a `forum` part. Without one, it leaves the setting alone and prints a "To do" line.

This is the REST call "Update a repository" ([REST API endpoints for repositories](https://docs.github.com/en/rest/repos/repos#update-a-repository)). Its body parameters:

| Parameter | Values | Meaning |
| --- | --- | --- |
| `has_wiki` | `true`, `false` | `false` turns the wiki off. |
| `has_projects` | `true`, `false` | `false` turns Projects off. |
| `has_pull_requests` | `true`, `false` | "Either true to allow pull requests for this repository or false to prevent pull requests." |
| `pull_request_creation_policy` | `all`, `collaborators_only` | Who can create pull requests. |
| `default_branch` | a branch name | "Updates the default branch for this repository." |
| `description` | text | The description. |

`has_pull_requests: false` is the same as clearing Pull requests under Features in the repository's Settings. The Pull requests tab is hidden, no one can see existing pull requests or open new ones, and turning the feature on again brings the old ones back ([Disabling pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-pull-requests), [the changelog entry of 13 February 2026](https://github.blog/changelog/2026-02-13-new-repository-settings-for-configuring-pull-request-access/)).

`pull_request_creation_policy: collaborators_only` is the milder setting. The tab stays, everyone can read and comment on pull requests, and only collaborators can open them. The script doesn't use it, since a project with a forum category takes no pull requests.

`has_discussions` is in the REST response for a repository, but "Update a repository" doesn't take it. Step 4 turns Discussions on or off.

### 4. Limit who can open issues to collaborators, and set Discussions

REST can't set this. GraphQL can: the `updateRepository` mutation takes `issueCreationPolicy`, an enum whose values are `ALL` ("Anyone can create issues.") and `COLLABORATORS_ONLY` ("Only collaborators can create issues."), and `hasDiscussionsEnabled` ([GraphQL schema](https://docs.github.com/public/fpt/schema.docs.graphql), the types `UpdateRepositoryInput` and `IssueCreationPolicy`). Read the current value, which the REST response doesn't carry, then set it:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api graphql -f query='
  query { repository(owner: "setdef", name: "widget") { id issueCreationPolicy } }'

gh api graphql -f id=REPOSITORY_ID -f query='
  mutation($id: ID!) {
    updateRepository(input: {repositoryId: $id, issueCreationPolicy: COLLABORATORS_ONLY}) {
      clientMutationId
    }
  }'
```
<!-- SPDX-SnippetEnd -->

`REPOSITORY_ID` is the `id` from the first call. The same setting is under Settings, Features, Issues, "Creation allowed by: Collaborators only" ([Restrict issue creation to collaborators only](https://github.blog/changelog/2026-06-29-restrict-issue-creation-to-collaborators-only/), [Disabling issues](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-issues)). The script prints that path when the mutation fails.

The setting has no expiry. People without write access can't create issues from the Issues tab, comments, Discussions, Projects, or Copilot. It restricts creating issues, and the sources above say nothing about commenting on an existing issue. In an organization's repository, collaborators are people with the triage, write, maintain, or admin role ([the changelog entry of 3 August 2026](https://github.blog/changelog/2026-08-03-triage-role-can-bypass-issue-creation-restrictions/) adds triage; the pages on pull requests and issues differ on whether the list includes it). In a personal repository, a collaborator is anyone invited to it.

#### Why not interaction limits

The REST API also has interaction limits, `PUT /repos/{owner}/{repo}/interaction-limits` with `limit=collaborators_only` ([REST API endpoints for repository interactions](https://docs.github.com/en/rest/interactions/repos), [Limiting interactions in your repository](https://docs.github.com/en/communities/moderating-comments-and-conversations/limiting-interactions-in-your-repository)). They differ from the setting in step 3 in four ways that matter here:

- They expire. `expiry` takes `one_day` (the default), `three_days`, `one_week`, `one_month`, or `six_months`. The longest is six months, and there is no value for a limit that never ends. After that, "users can resume normal activity in your repository."
- They apply to a public repository.
- They also stop people without write access from commenting, reacting, and editing their comments, which the setting in step 3 doesn't.
- An interaction limit set on the owning organization or user takes over: the repository's `PUT` and `DELETE` answer 409.

To use one anyway, put the call in a calendar, and repeat it before the six months end:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api -X PUT repos/setdef/widget/interaction-limits \
  -f limit=collaborators_only -f expiry=six_months
```
<!-- SPDX-SnippetEnd -->

Use the web path when the call is easier by hand: Settings, Moderation options, Interaction limits.

### 5. Make trunk the default branch

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api -X PATCH repos/setdef/widget -f default_branch=trunk
```
<!-- SPDX-SnippetEnd -->

GitHub's page on changing the default branch says the repository "must have more than one branch", and that an organization's rulesets can require an organization administrator ([Changing the default branch](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-branches-in-your-repository/changing-the-default-branch)). The script sends this call only when a branch named `trunk` exists. When the call fails, the script prints the web path: Settings, then "Default branch". To have new repositories in an organization start on `trunk`, an organization owner can set the default branch name for the organization ([Managing the default branch name for repositories in your organization](https://docs.github.com/en/organizations/managing-organization-settings/managing-the-default-branch-name-for-repositories-in-your-organization)).

### 6. Set the collaborators' roles

For each account in `github.yml`, read its role, and set it when it differs:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/collaborators/SOME-ACCOUNT/permission --jq .role_name

echo '{"permission":"maintain"}' | gh api -X PUT repos/setdef/widget/collaborators/SOME-ACCOUNT --input -
```
<!-- SPDX-SnippetEnd -->

These are "Get repository permissions for a user" and "Add a repository collaborator" in [REST API endpoints for collaborators](https://docs.github.com/en/rest/collaborators/collaborators). The `permission` field of the `PUT` takes `pull`, `triage`, `push`, `maintain`, `admin`, or the name of a custom role (the page also lists `moderate`, which `github.yml` doesn't take). It is valid only on repositories that an organization owns. `role_name` in the answer is the role that GitHub reports, which spells `pull` as `read` and `push` as `write`; the script compares with those names. The `PUT` answers `201` with an invitation when the account isn't yet a collaborator and isn't a member of the organization, and the report says the account must accept it. It answers `204` when it adds or changes the role at once.

Before it sets any role, the script lists the open invitations (`GET repos/setdef/widget/invitations?per_page=100`, "List repository invitations" in [REST API endpoints for repository invitations](https://docs.github.com/en/rest/collaborators/invitations)). An account with an open invitation for the listed role is left alone, and the report says under "To do" that the account hasn't accepted it. GitHub lists invitations only for an account with admin rights, so for any other account the script reads a "forbidden" answer as no invitations. The invitation list spells roles as `read`, `write`, `maintain`, `triage`, and `admin`.

The script then lists the repository's direct collaborators (`GET repos/setdef/widget/collaborators?affiliation=direct&per_page=100`, one page) and prints a "To do" line for each account that `github.yml` doesn't list, other than the account that runs the script. It removes no one. Remove an account under Settings, Collaborators.

### 7. Ask the forum about the category

When the project file has a `forum` part and `github.yml` has a `forum_url`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
curl -sS -o /dev/null -w '%{http_code}' https://forum.example.com/c/widget/show.json
```
<!-- SPDX-SnippetEnd -->

The script prints a "To do" line that points to the forum runbook when the answer isn't `200`, and when `curl` fails. It sets nothing from the answer. Without a `forum_url`, the "To do" line says the category was not checked.

### 8. Make the local folder

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
git init -b trunk ~/Developer/setdef/widget
git -C ~/Developer/setdef/widget remote add origin git@github.com:setdef/widget.git
```
<!-- SPDX-SnippetEnd -->

`git init` creates the folder when it is missing. The script checks for `.git` first. In a folder that has one, it reads the branch and `origin` and changes nothing but a missing `origin`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
git -C ~/Developer/setdef/widget branch --show-current
git -C ~/Developer/setdef/widget remote get-url origin
git -C ~/Developer/setdef/widget remote add origin git@github.com:setdef/widget.git   # only when origin is missing
```
<!-- SPDX-SnippetEnd -->

An `origin` that names the same repository is right in any form: `https://github.com/ORG/NAME`, `git@github.com:ORG/NAME`, or `ssh://git@github.com/ORG/NAME`, with or without `.git`, in any letter case. The script adds the SSH form.

It never renames the branch. When the branch isn't `trunk`, it prints the rename command as a "To do" line, and the audit counts it as drift.

## What the API can't do

Everything in this runbook can be done through `gh` and the API. Two settings take GraphQL instead of REST (issue creation and Discussions, in step 4), and GitHub's page on the default branch says changing it needs more than one branch, so step 5 can fail on a repository that has only `trunk`. The script prints the web path for each step that fails, and exits with 1.

## Afterward

- Add the repository's license, README, and first commit in `~/Developer/setdef/widget`, then push `trunk` and run the script again (step 4 of "Run the script").
- Add anyone who isn't in `github.yml` under Settings, Collaborators. Anyone not listed there can't open an issue. To give them the same role on every repository, add them to `github.yml` instead.
- If the report says to run the forum setup, run it ([Setting up a project's category on a Discourse forum](../../forum/new_project_setup/README.md)).
