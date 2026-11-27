# Setting up a new repository

Give each new setdef repository the same settings, on GitHub and on your computer: no wiki, no Projects, no pull requests, only collaborators can open issues, `trunk` as the default branch, and a local folder with `origin` set. Run `github/new_repo_setup/new_repo_setup.rb` to do it, or follow the commands under "What the script does" to do it by hand.

The examples use a repository named `widget` in the organization `setdef`, with the folder `~/Developer/setdef/widget`.

## Before you start

- The GitHub CLI, `gh`, logged in as a person who can create repositories in the organization and has admin access to them. The script runs `gh`, and each repository setting needs that access.
- Ruby 3.2 or later for the script. It uses only the standard library, so there is nothing to install.
- Git 2.28 or later, for `git init -b`.
- A name `ORG/NAME`, whether the repository is public or private, and a one-line description.

## Run the script

1. Print the commands, and change nothing:

   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb --dry-run --public \
     --description "A widget" setdef/widget
   ```

   A dry run runs the commands that only read, and prints each command that would change something, after the words "Would run". It lists the changes it would make, worded as "Would change".

2. Run it:

   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb --public \
     --description "A widget" setdef/widget
   ```

   The script says on standard error what it is about to run before each command that changes something. It prints a report on standard output: a line for each setting that is already right, a line for each change, and "Nothing to change." when there was none.

3. Make the first commit in `~/Developer/setdef/widget`, then push `trunk`:

   ```zsh
   git push -u origin trunk
   ```

4. Run the script again. A new repository has no branches, so the first run could not make `trunk` its default branch, and said so. Now `trunk` exists, and the second run makes it the default.

The script can run again at any time. It creates only what is missing and sends only the settings that differ, so on an existing repository it applies the settings and creates nothing. `--public` or `--private` is required only when the repository doesn't exist. An existing repository keeps its visibility: when it differs from the option, the report says so and leaves it, since making a repository public is hard to undo.

| Option | What it does |
| --- | --- |
| `--public`, `--private` | The visibility of a repository the script creates. |
| `--description TEXT` | The description. The script sets it on a new repository, and on an existing one when it differs. Without the option, an existing description stays. |
| `--path DIR` | The local folder. The default is `~/Developer/ORG/NAME`. |
| `--gh COMMAND` | Run another command in place of `gh`, such as `--gh "gh-other"`. It must take the same arguments as `gh`. |
| `--discussions on\|off` | Turn Discussions on or off. Without it, Discussions stay as they are, because setdef's repositories differ on it. |
| `-n`, `--dry-run` | Change nothing. |

`ruby github/new_repo_setup/new_repo_setup.rb --help` prints the script's manual. It exits with 0 on success, 1 when a command fails or `origin` points at another repository (the script leaves `origin` alone), and 2 for bad usage.

When the local folder already holds a Git repository, the script leaves its branch and history alone, and only checks `origin`. The script runs `git init -b trunk` only when the folder has no `.git`.

## What the script does

Each step is one `gh` or `git` command. The script runs them as argument arrays, without a shell.

### 1. Create the repository

```zsh
gh repo create setdef/widget --public --description "A widget"
```

`gh repo create` takes `--public`, `--private`, or `--internal`, and `--description`. It gives the repository the default branch name that the account or organization has configured, and no branches until the first push ([`gh repo create`](https://cli.github.com/manual/gh_repo_create)).

### 2. Turn off the wiki, Projects, and pull requests

```zsh
gh api -X PATCH repos/setdef/widget \
  -F has_wiki=false -F has_projects=false -F has_pull_requests=false
```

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

`pull_request_creation_policy: collaborators_only` is the milder setting. The tab stays, everyone can read and comment on pull requests, and only collaborators can open them. The script doesn't use it, since setdef's repositories take no pull requests.

`has_discussions` is in the REST response for a repository, but "Update a repository" doesn't take it. Step 3 turns Discussions on or off with `--discussions`.

### 3. Limit who can open issues to collaborators

REST can't set this. GraphQL can: the `updateRepository` mutation takes `issueCreationPolicy`, an enum whose values are `ALL` ("Anyone can create issues.") and `COLLABORATORS_ONLY` ("Only collaborators can create issues."), and `hasDiscussionsEnabled` ([GraphQL schema](https://docs.github.com/public/fpt/schema.docs.graphql), the types `UpdateRepositoryInput` and `IssueCreationPolicy`). Read the current value, which the REST response doesn't carry, then set it:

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

`REPOSITORY_ID` is the `id` from the first call. The same setting is under Settings, Features, Issues, "Creation allowed by: Collaborators only" ([Restrict issue creation to collaborators only](https://github.blog/changelog/2026-06-29-restrict-issue-creation-to-collaborators-only/), [Disabling issues](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-issues)). The script prints that path when the mutation fails.

The setting has no expiry. People without write access can't create issues from the Issues tab, comments, Discussions, Projects, or Copilot. It restricts creating issues, and the sources above say nothing about commenting on an existing issue. In an organization's repository, collaborators are people with the triage, write, maintain, or admin role ([the changelog entry of 3 August 2026](https://github.blog/changelog/2026-08-03-triage-role-can-bypass-issue-creation-restrictions/) adds triage; the pages on pull requests and issues differ on whether the list includes it). In a personal repository, a collaborator is anyone invited to it.

#### Why not interaction limits

The REST API also has interaction limits, `PUT /repos/{owner}/{repo}/interaction-limits` with `limit=collaborators_only` ([REST API endpoints for repository interactions](https://docs.github.com/en/rest/interactions/repos), [Limiting interactions in your repository](https://docs.github.com/en/communities/moderating-comments-and-conversations/limiting-interactions-in-your-repository)). They differ from the setting in step 3 in four ways that matter here:

- They expire. `expiry` takes `one_day` (the default), `three_days`, `one_week`, `one_month`, or `six_months`. The longest is six months, and there is no value for a limit that never ends. After that, "users can resume normal activity in your repository."
- They apply to a public repository.
- They also stop people without write access from commenting, reacting, and editing their comments, which the setting in step 3 doesn't.
- An interaction limit set on the owning organization or user takes over: the repository's `PUT` and `DELETE` answer 409.

To use one anyway, put the call in a calendar, and repeat it before the six months end:

```zsh
gh api -X PUT repos/setdef/widget/interaction-limits \
  -f limit=collaborators_only -f expiry=six_months
```

Use the web path when the call is easier by hand: Settings, Moderation options, Interaction limits.

### 4. Make trunk the default branch

```zsh
gh api -X PATCH repos/setdef/widget -f default_branch=trunk
```

GitHub's page on changing the default branch says the repository "must have more than one branch", and that an organization's rulesets can require an organization administrator ([Changing the default branch](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-branches-in-your-repository/changing-the-default-branch)). The script sends this call only when a branch named `trunk` exists. When the call fails, the script prints the web path: Settings, then "Default branch". To have new repositories in an organization start on `trunk`, an organization owner can set the default branch name for the organization ([Managing the default branch name for repositories in your organization](https://docs.github.com/en/organizations/managing-organization-settings/managing-the-default-branch-name-for-repositories-in-your-organization)).

### 5. Make the local folder

```zsh
git init -b trunk ~/Developer/setdef/widget
git -C ~/Developer/setdef/widget remote add origin https://github.com/setdef/widget.git
```

`git init` creates the folder when it is missing. The script checks for `.git` first, and checks `origin` with `git remote get-url origin`.

## What the API can't do

Everything in this runbook can be done through `gh` and the API. Two settings take GraphQL instead of REST (issue creation and Discussions), and GitHub's page on the default branch says changing it needs more than one branch, so step 4 can fail on a repository that has only `trunk`. The script prints the web path for each step that fails, and exits with 1.

## Afterward

- Add the repository's license, README, and first commit in `~/Developer/setdef/widget`, then push `trunk` and run the script again (step 4 of "Run the script").
- Add collaborators under Settings, Collaborators. Anyone not listed there can't open an issue.
