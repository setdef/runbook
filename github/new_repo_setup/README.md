# Setting up a new repository

Give each new setdef repository the same settings, on GitHub and on your computer: no wiki, no Projects, issues on and open only to collaborators, private vulnerability reporting for a public repository, immutable releases, tag rulesets for release tags, `trunk` as the default branch before 1.0.0 and `stable` from then on, the same collaborators in the same roles, and a local clone whose `origin` is the repository. Two more settings follow from whether the project takes patches and questions on the forum: pull requests and Discussions. A project whose workflows act as setdef/Cutter's GitHub App also gets what that App needs, a project that publishes a GitHub Pages site built by a GitHub Actions workflow gets that site, and a project that publishes gems with Cutter gets the environment `rubygems`. For a project whose releases Cutter publishes to a Homebrew tap or a Scoop bucket, the organization that owns it allows deploy keys. Made by hand, each of these is a change someone can forget, and you find a forgotten one only later, such as when someone outside the project opens an issue. `github/new_repo_setup/new_repo_setup.rb` makes every change, the same way on every run, and [What the script does](#what-the-script-does) shows each one as a command, with the reasons behind it, for doing it by hand or for seeing what the script changes.

On a public repository, the script also lets only collaborators comment on issues. GitHub ends such a limit after six months, so [run the audit](../audit/README.md) at least once a month ([Limit who can comment](#limit-who-can-comment)).

The examples set up a public repository, `setdef/widget`, with its clone in `~/code/setdef/widget`. Run every command from the root of this repository.

## Before you start

- The GitHub CLI, `gh`, signed in as you, with an account that can create repositories in the organization. The script refuses to create a repository as an automation account (see [Why a person runs it](#why-a-person-runs-it)).
- Ruby 3.2 or later. The script uses only Ruby's standard library, so there is nothing to install.
- Git 2.28 or later, for `git init -b`.
- curl, when the project has a category on the forum.
- For a repository that your account owns, rather than an organization, a separate site file and project file (see [A personal account's repository](#a-personal-accounts-repository)).

## Set up the repository

1. Copy `github/github.example.yml` to `github/github.yml`, the site file, and edit it. Git ignores `github/github.yml`, since its values differ from one computer to the next. It lists the accounts that collaborate on every repository, the forum's address, and where this computer keeps its clones:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   collaborators:
     widget-bot: maintain
   forum_url: https://forum.example.com
   local_root: ~/code
   ```
   <!-- SPDX-SnippetEnd -->

   With `local_root: ~/code`, the clone of `setdef/widget` is `~/code/setdef/widget`. To keep one clone somewhere else, list it under `local_folders`, or pass `--path DIR` when you run the script. [The files](#the-files) lists every key.

2. Write the project file, `projects/widget.yml`. This script reads its `github` part, and only the `slug` of its `forum` part:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   github:
     repository: setdef/widget
     visibility: public
     description: A widget
   forum:
     slug: widget
     name: Widget
     # The forum runbook's script reads the rest of this part.
   ```
   <!-- SPDX-SnippetEnd -->

   Leave out the `forum` part when the project takes no patches or questions on the forum. With a `forum` part, the script turns pull requests and Discussions off; without one, it turns Discussions on and leaves pull requests as they are (see [Settings that follow from the project file](#settings-that-follow-from-the-project-file)). [Setting up a project's category on a Discourse forum](../../forum/new_project_setup/README.md) describes the rest of the `forum` part.

3. Print the commands that would change something, and change nothing:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb --dry-run projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run runs the commands that only read, and prints each command that would change something after "Would run". Then it prints the report, with each change worded as "Would change". For a repository that doesn't exist yet:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Would run: gh repo create setdef/widget --public --description A\ widget
   Would run: gh api -X PATCH repos/setdef/widget -F has_wiki\=false -F has_projects\=false -F has_issues\=true -F has_pull_requests\=false
   Would run: gh api graphql -f query\=mutation\(\$input:\ UpdateRepositoryInput\!\)\ \{\ updateRepository\(input:\ \$input\)\ \{\ clientMutationId\ \}\ \} -f input\[repositoryId\]\=REPOSITORY_ID -f input\[issueCreationPolicy\]\=COLLABORATORS_ONLY -F input\[hasDiscussionsEnabled\]\=false
   Would run: gh api -X PUT repos/setdef/widget/private-vulnerability-reporting
   Would run: gh api -X PUT repos/setdef/widget/interaction-limits -f limit\=collaborators_only -f expiry\=six_months
   Would run: gh api -X PUT repos/setdef/widget/immutable-releases
   Would run: gh api -X POST repos/setdef/widget/rulesets -f name\=Release\ tags -f target\=tag -f enforcement\=active -f conditions\[ref_name\]\[include\]\[\]\=refs/tags/\*\*/v\[0-9\]\* -f conditions\[ref_name\]\[exclude\]\[\] -f rules\[\]\[type\]\=update -f rules\[\]\[type\]\=deletion -f bypass_actors\[\]
   Would run: gh api -X POST repos/setdef/widget/rulesets -f name\=Release\ 1.0.0 -f target\=tag -f enforcement\=active -f conditions\[ref_name\]\[include\]\[\]\=refs/tags/\*\*/v1.0.0 -f conditions\[ref_name\]\[exclude\]\[\] -f rules\[\]\[type\]\=creation -f rules\[\]\[type\]\=update -f rules\[\]\[type\]\=deletion -F bypass_actors\[\]\[actor_id\]\=5 -f bypass_actors\[\]\[actor_type\]\=RepositoryRole -f bypass_actors\[\]\[bypass_mode\]\=always
   Would run: gh api -X PUT repos/setdef/widget/collaborators/widget-bot -f permission\=maintain
   Would run: git init -b trunk /Users/you/code/setdef/widget
   Would run: git -C /Users/you/code/setdef/widget remote add origin git@github.com:setdef/widget.git
   Would change: created setdef/widget (public) with the description "A widget"
   Would change: turned the wiki off
   Would change: turned Projects off
   Would change: turned issues on
   Would change: turned pull requests off
   Would change: limited who can open issues to collaborators
   Would change: turned Discussions off
   Would change: turned private vulnerability reporting on
   Would change: limited who can comment to collaborators for six months
   Would change: turned immutable releases on
   Would change: created the ruleset "Release tags": no one may update or delete a version tag
   Would change: created the ruleset "Release 1.0.0": only the repository admin role may create, update, or delete v1.0.0
   Would change: set widget-bot to maintain (was none)
   Would change: ran git init -b trunk in /Users/you/code/setdef/widget
   Would change: set origin to git@github.com:setdef/widget.git
   To do: Make the first commit, then push trunk, then run ruby /Users/you/runbook/github/new_repo_setup/new_repo_setup.rb /Users/you/runbook/projects/widget.yml again; GitHub makes the first branch pushed to an empty repository its default branch (https://docs.github.com/en/pull-requests/reference/branches#about-the-default-branch), and the run checks that it is trunk. First check that git -C /Users/you/code/setdef/widget status lists no file that mustn't be public. Then run: git -C /Users/you/code/setdef/widget add -A, git -C /Users/you/code/setdef/widget commit -m "chore: first commit", git -C /Users/you/code/setdef/widget push -u origin trunk
   ```
   <!-- SPDX-SnippetEnd -->

   For a project with a `forum` part, the dry run also asks the forum whether the category exists, and before it does, it prints on standard error: `About to ask the forum whether the category widget exists: GET https://forum.example.com/c/widget/show.json`.

4. Run it:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   Before each command that changes something, the script prints it on standard error after "About to run", and before it asks the forum about the category, it prints the same line as the dry run. On standard output it prints the report: "Already" for each setting that is right, "Changed" for each change, "Nothing to change." when there is none, and "To do" for each thing it leaves to you.

   It exits with status 0 when the repository is set up. It exits with 1 when a command fails or runs past its time limit ([What the script does](#what-the-script-does)), or when the clone's `origin` points at another repository, which it leaves alone. When step 4, 5, 6, 7, 8, 9, 10, 11, or 12 of [What the script does](#what-the-script-does) fails, the script also prints the place in Settings to do it by hand. It exits with 2, and changes nothing, for bad usage, a bad site or project file, no folder for the clone, or, when the repository doesn't exist yet, `gh` signed in as an account that `github.yml` lists with a role below `admin`.

5. Make the first commit in `~/code/setdef/widget`, with the repository's license and README, then push `trunk`. `git push` has nothing to push until there is a commit. Before the commit, run `git status` and check that it lists no file that mustn't be public. Private files that a project keeps beside its code belong in `.git/info/exclude`, which Git reads like `.gitignore` but which no commit carries. So does an editor's or IDE's folder that isn't part of the project, such as `.idea/`.

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   git -C ~/code/setdef/widget status
   git -C ~/code/setdef/widget add -A
   git -C ~/code/setdef/widget commit -m "chore: first commit"
   git -C ~/code/setdef/widget push -u origin trunk
   ```
   <!-- SPDX-SnippetEnd -->

6. Run the script again. A new repository has no branches, so the first run couldn't check the default branch. Now that `trunk` exists, the script checks that it is the default branch, and makes it the default if it isn't. (For a repository with a tag of 1.0.0 or later, the script brings `stable` to the newest release and checks it instead; see [step 7](#7-check-the-default-branch-and-the-stable-branch).) GitHub says the first branch in a repository is its default branch ([About the default branch](https://docs.github.com/en/pull-requests/reference/branches#about-the-default-branch)), so after your first push the report usually says "Already: the default branch is trunk" and "Nothing to change." That run confirms the state; it changes something only when the default branch is another branch, such as one that GitHub made the default before you pushed `trunk`.

The script can run again at any time. It creates only what is missing, and sends only the settings and roles that differ, so on an existing repository it creates nothing and applies the settings. An existing repository keeps its visibility: when that differs from the project file, the report says so under "To do" and the script leaves it, since making a repository public is hard to undo.

## Afterward

- Run [the audit](../audit/README.md) at least once a month, so that the limit on comments never ends unnoticed.
- For a project with `rubygems: true`, put its publishing job in the environment, and delete each gem's trusted publisher that has no environment ([step 11](#11-limit-which-runs-can-push-the-projects-gems)).
- For a project with `homebrew: true` or `scoop: true`, set up each missing tap or bucket, and then connect the project to it ([step 12](#set-up-the-tap-or-the-bucket-before-you-connect)).
- If the report says to run the forum setup, run it ([Setting up a project's category on a Discourse forum](../../forum/new_project_setup/README.md)).
- Add anyone that `github.yml` doesn't list under Settings, Collaborators, since only collaborators can open issues. To give someone the same role on every repository, add them to `github.yml` instead.
- When the report says the clone is on another branch than `trunk`, run the command it prints, a `switch` to `trunk` or a rename. A repository with a tag of 1.0.0 or later gets no such line.

## A personal account's repository

The script sets up a repository that your GitHub account owns, such as `OWNER/widget`, with the same settings. Keep its files apart from setdef's:

- Write a separate site file, outside this repository, such as `~/github-personal.yml`, and pass it with `--config`. `github/github.yml` lists setdef's collaborators, and the script would give each of them a role on your repository.
- Keep the project file outside `projects/`, such as `~/widget.yml` with `repository: OWNER/widget`. `projects/` is setdef's list of projects, and the audit reads every file in it when you name none.
- List each account that works on the repository as `push`. A personal account's repository has two levels of access: its owner's, and a collaborator's, under which a person can read and push ([Permission levels for a personal account repository](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/permission-levels-for-a-personal-account-repository)). The script invites an account listed as `push`, and for any other role it prints a "To do" line and sends nothing ([step 8](#8-set-the-collaborators-roles)). List yourself as `admin`, or leave yourself out.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```yaml
collaborators:
  widget-bot: push
local_root: ~/code
```
<!-- SPDX-SnippetEnd -->

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
ruby github/new_repo_setup/new_repo_setup.rb --config ~/github-personal.yml --dry-run ~/widget.yml
```
<!-- SPDX-SnippetEnd -->

Then run it without `--dry-run`. A "To do" line that says to run the script again gives the same `--config`. To check the repository for drift, give the audit both files: `ruby github/audit/audit.rb --config ~/github-personal.yml ~/widget.yml`.

## Reference

`ruby github/new_repo_setup/new_repo_setup.rb --help` prints the script's manual, with every option and exit status. `--config FILE` reads another site file in place of `github/github.yml` (a relative path is taken from the current folder), and `--gh COMMAND` runs another command in place of `gh`, one that takes the same arguments. A "To do" line that says to run the script again gives the command with the `--config`, `--path`, and `--gh` you gave, each path made absolute, so the next run reads the same files.

### The files

The script reads two files and writes neither.

The site file, `github/github.yml`:

| Key | Required | What it holds |
| --- | --- | --- |
| `collaborators` | yes | A mapping of account name to role: one of GitHub's repository roles `pull`, `triage`, `push`, `maintain`, or `admin` ([Repository roles for an organization](https://docs.github.com/en/organizations/managing-user-access-to-your-organizations-repositories/managing-repository-roles/repository-roles-for-an-organization)). On a personal account's repository, only `push`, and `admin` for its owner ([A personal account's repository](#a-personal-accounts-repository)). It may be empty, `{}`. |
| `forum_url` | no | The forum's address, with no path. Without it, the script doesn't ask the forum about a project's category, and says so under "To do". |
| `local_folders` | no | A mapping of repository, `ORG/NAME`, to the folder of its clone on this computer. The script ignores the letter case of `ORG/NAME`. |
| `local_root` | no | A folder that holds `ORG/NAME` for each repository that `local_folders` leaves out. |
| `app_id` | for `cutter_app: true` | The ID of setdef/Cutter's GitHub App, a whole number such as `123456`, without quotes. `register_app.rb` prints it when it registers the App. The script and the audit read it only for a project file with `cutter_app: true`, and stop with exit status 2 when such a project needs it and it is missing ([step 9](#9-give-the-repository-what-cutters-github-app-needs)). |
| `app_key` | for `cutter_app: true` | Where `register_app.rb` saved the private key of setdef/Cutter's GitHub App: `op_reference`, a 1Password secret reference, or `file`, a path ([Registering the GitHub App for CI](../register_app/README.md#app_key-in-the-site-file)). The script reads it only for a project file with `cutter_app: true`, and stops with exit status 2 when such a project needs it and it is missing or malformed. The audit never reads it. |

A folder starts with `/` or `~/`. On Windows, it may also start with a drive letter, a colon, and `/` or `\`, such as `C:/Users/you/code` or `C:\Users\you\code`. Write a folder with backslashes without quotes or in single quotes, since YAML reads a backslash in double quotes as the start of an escape. Write a network share with slashes, `//server/share/code`; the form with backslashes, `\\server\share\code`, is refused. On any other system, `C:/code` is a path relative to the current folder, so the script refuses it. `github.yml` is the only file in this repository that holds a folder, since the layout differs from one computer to the next. When `local_folders` doesn't list the repository, there's no `local_root`, and there's no `--path`, the script exits with 2 before it changes anything. A relative path given to `--path` or `--config` is taken from the current folder, and one that starts with `~/` from your home folder. On Windows, both also take a path that starts with a drive letter.

The `github` part of the project file:

| Key | Required | What it holds |
| --- | --- | --- |
| `repository` | yes | The repository, written `ORG/NAME`. |
| `visibility` | yes | `public` or `private`. |
| `description` | no | The repository's description. Without one, the script leaves the description as it is. |
| `cutter_app` | no | `true` when the project's workflows act as setdef/Cutter's GitHub App, and `false`, the default, when they don't. With `true`, the script gives the repository what the App needs ([step 9](#9-give-the-repository-what-cutters-github-app-needs)). |
| `pages` | no | `actions` when the project publishes a GitHub Pages site that a GitHub Actions workflow builds and deploys, the only value. With `actions`, the script makes the site's source that workflow ([step 10](#10-publish-a-github-pages-site-that-a-workflow-builds)). Without the key, the script leaves the repository's Pages site as it is. |
| `rubygems` | no | `true` when the project publishes gems with setdef/Cutter, and `false`, the default, when it doesn't. With `true`, the script sets up the environment `rubygems` ([step 11](#11-limit-which-runs-can-push-the-projects-gems)). It doesn't depend on `cutter_app`. |
| `homebrew` | no | `true` when the project publishes through Homebrew with setdef/Cutter, to the repository `homebrew-tap` of its owner, and `false`, the default, when it doesn't ([step 12](#12-let-releases-go-to-a-homebrew-tap-or-a-scoop-bucket)). |
| `scoop` | no | `true` when the project publishes through Scoop with setdef/Cutter, to the repository `scoop-bucket` of its owner, and `false`, the default, when it doesn't ([step 12](#12-let-releases-go-to-a-homebrew-tap-or-a-scoop-bucket)). |

From the `forum` part, the script reads only `slug`, and whether the part is there.

### Settings that follow from the project file

A project with a `forum` part takes its patches and questions on the forum, so:

- Pull requests are off, since patches arrive by email in the forum category. Without a `forum` part, the script leaves pull requests as they are, and says so under "To do".
- Discussions are off, since questions go to the forum, and two places for them would split the answers. Without a `forum` part, Discussions are on, because only collaborators can open issues, and everyone else needs somewhere to ask.

The script takes both settings from the project file, never from what the forum has now. A project's category may not exist yet when you run this runbook, and either order of the two runbooks ends in the same state ([Setting up a new project](../../new_project/README.md)).

### Why a person runs it

GitHub makes whoever creates a repository its admin, so an automation account that created a repository would be its admin. The script gives each account in `github.yml` its listed role, which for an automation account is lower, and it can do that only after a person has created the repository.

So before it creates a repository, the script runs `gh api user --jq .login`. When that account is one that `github.yml` lists with a role below `admin`, the script creates and changes nothing, prints this on standard error, and exits with 2:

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

The check ignores letter case, as GitHub does in account names. A run on a repository that exists creates nothing, so it goes ahead with any account. A dry run creates nothing either, so it goes ahead too, and prints the message as a "To do" line, followed by "Without --dry-run, the script stops here, before it creates anything, and exits with 2."

### What the script does

Each step is one `gh`, `git`, or `curl` command, here in the form to type by hand. The script runs each as an argument array, without a shell, gives each command the standard input of the terminal you ran the script from, and gives `gh api` each setting as a field: `-f key=value` for a string, and `-F key=value` for `true`, `false`, and numbers, which `-F` turns into JSON values ([`gh api`](https://cli.github.com/manual/gh_api)). It sends `gh api` no body on standard input. The one command that gets input on a pipe is `gh secret set` in step 9, which gets the App's private key. That command writes to your terminal's standard output in place of a pipe, so it still has your terminal on one end.

The script gives each command 180 seconds. `gh` has no option for a time limit, so the script waits for the command itself, and when the command runs longer, kills it, stops, and exits with 1, saying which command ran past how many seconds. A call that never answers therefore holds the script for 180 seconds. The `per_page=100` in the `gh api --paginate` of [step 7](#7-check-the-default-branch-and-the-stable-branch) is why one request covers 100 items, so a repository with thousands of tags takes tens of requests, in far less than 180 seconds. The `curl` command of [step 13](#13-ask-the-forum-about-the-category) has its own limit, `--max-time 30`, which ends the request after 30 seconds.

#### 1. Check who is signed in

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api user --jq .login
```
<!-- SPDX-SnippetEnd -->

The script runs this only when GitHub answers 404 to `gh api repos/setdef/widget`, just before it creates the repository in step 2. It stops with exit status 2 when the login is an account that `github.yml` lists with a role below `admin` ([Why a person runs it](#why-a-person-runs-it)).

#### 2. Create the repository

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh repo create setdef/widget --public --description "A widget"
```
<!-- SPDX-SnippetEnd -->

The script runs this only when GitHub answers 404 to `gh api repos/setdef/widget`. `gh repo create` takes `--public`, `--private`, or `--internal`, and `--description`. It gives the repository the default branch name that the account or organization has configured, and no branches until the first push ([`gh repo create`](https://cli.github.com/manual/gh_repo_create)).

#### 3. Turn off the wiki and Projects, turn on issues, and, with a forum category, turn off pull requests

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api -X PATCH repos/setdef/widget \
  -F has_wiki=false -F has_projects=false -F has_issues=true -F has_pull_requests=false
```
<!-- SPDX-SnippetEnd -->

The script sends only the settings that differ, and the description too when the project file has one that differs. It sends `has_pull_requests=false` only when the project file has a `forum` part. GitHub turns issues on in a new repository, but someone may turn them off later, and then neither the project's collaborators nor setdef/Cutter, which files an issue for work it can't finish, can open one. So the script turns them back on, and step 4 limits who can open them.

This is the REST call "Update a repository" ([REST API endpoints for repositories](https://docs.github.com/en/rest/repos/repos#update-a-repository)). The body parameters this runbook uses:

| Parameter | Values | Meaning |
| --- | --- | --- |
| `has_wiki` | `true`, `false` | `false` turns the wiki off. |
| `has_projects` | `true`, `false` | `false` turns Projects off. |
| `has_issues` | `true`, `false` | `true` turns issues on. |
| `has_pull_requests` | `true`, `false` | "Either true to allow pull requests for this repository or false to prevent pull requests." |
| `pull_request_creation_policy` | `all`, `collaborators_only` | Who can create pull requests. |
| `default_branch` | a branch name | "Updates the default branch for this repository." |
| `description` | text | The description. |

`has_pull_requests: false` is the same as clearing Pull requests under Features in the repository's Settings. The Pull requests tab is hidden, no one can see existing pull requests or open new ones, and turning the feature on again brings the old ones back ([Disabling pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-pull-requests), [the changelog entry of 13 February 2026](https://github.blog/changelog/2026-02-13-new-repository-settings-for-configuring-pull-request-access/)).

`pull_request_creation_policy: collaborators_only` is the milder setting. The tab stays, everyone can read and comment on pull requests, and only collaborators can open them. The script doesn't use it, since a project with a forum category takes no pull requests.

`has_discussions` is in the REST answer for a repository, but "Update a repository" doesn't take it, so step 4 sets Discussions.

#### 4. Limit who can open issues to collaborators, and set Discussions

REST can't set who can open issues. GraphQL can: the `updateRepository` mutation takes `issueCreationPolicy`, an enum whose values are `ALL` ("Anyone can create issues.") and `COLLABORATORS_ONLY` ("Only collaborators can create issues."), and `hasDiscussionsEnabled` ([GraphQL schema](https://docs.github.com/public/fpt/schema.docs.graphql), the types `UpdateRepositoryInput` and `IssueCreationPolicy`). Read the repository's id and current values, then set them, with `false` for Discussions when the project has a `forum` part and `true` when it has none:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api graphql -f query='
  query { repository(owner: "setdef", name: "widget") { id issueCreationPolicy hasDiscussionsEnabled } }'

gh api graphql \
  -f query='mutation($input: UpdateRepositoryInput!) { updateRepository(input: $input) { clientMutationId } }' \
  -f 'input[repositoryId]=REPOSITORY_ID' \
  -f 'input[issueCreationPolicy]=COLLABORATORS_ONLY' \
  -F 'input[hasDiscussionsEnabled]=false'
```
<!-- SPDX-SnippetEnd -->

`REPOSITORY_ID` is the `id` from the first call. For GraphQL, `gh api` reads "all fields other than `query` and `operationName`" as variables, and `input[key]=value` nests a field under `input`. The script reads the repository's id and its Discussions setting from REST, and sends only the values that differ. In the web interface, the issue setting is under Settings, Features, Issues, "Creation allowed by: Collaborators only" ([Restrict issue creation to collaborators only](https://github.blog/changelog/2026-06-29-restrict-issue-creation-to-collaborators-only/), [Disabling issues](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-issues)). When the mutation fails, the script prints that place, and the Discussions setting to choose.

The setting has no expiry. People without write access can't create issues from the Issues tab, comments, Discussions, Projects, or Copilot. It limits creating issues only, and doesn't stop anyone from commenting on an issue that exists ([Limit who can comment](#limit-who-can-comment)). In an organization's repository, collaborators are people with the triage, write, maintain, or admin role ([the changelog entry of 3 August 2026](https://github.blog/changelog/2026-08-03-triage-role-can-bypass-issue-creation-restrictions/) adds triage; GitHub's pages on pull requests and on issues differ on whether the list includes it). In a personal repository, a collaborator is anyone invited to it.

##### Limit who can comment

The setting for opening issues doesn't stop comments: on a public repository, anyone with a GitHub account can still comment on an issue. setdef's AI agents work from its issues, so a stranger's comment can give one of them instructions (prompt injection). GitHub's interaction limit `collaborators_only` closes comments to everyone without write access to the repository. It also stops them from opening issues, creating pull requests, reacting, and editing their comments and titles ([Limiting interactions in your repository](https://docs.github.com/en/communities/moderating-comments-and-conversations/limiting-interactions-in-your-repository)). So an account that `github.yml` lists as `pull` or `triage` can't comment, and on a public repository whose project file has no `forum` part, people without write access can't open pull requests, although pull requests are on.

A limit ends, after six months at the longest. The script reads the repository's limit, and sends one for six months when there is none, when it admits more than collaborators, or when it has less than 60 days left:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/interaction-limits

gh api -X PUT repos/setdef/widget/interaction-limits \
  -f limit=collaborators_only -f expiry=six_months
```
<!-- SPDX-SnippetEnd -->

These are "Get interaction restrictions for a repository" and "Set interaction restrictions for a repository" in [REST API endpoints for repository interactions](https://docs.github.com/en/rest/interactions/repos). The first answers with `limit`, `origin`, and `expires_at`, or with an empty response when there is no limit. Both need admin access. For any other account GitHub answers `403` to the first, so the script prints a "To do" line that says who can comment wasn't checked, and sends nothing, and the audit doesn't count it as drift. The limit applies to public repositories, so the script leaves a private one alone. When the second call fails, the script prints the place in the web interface: Settings, then Moderation options, then Interaction limits.

**Keep the limit from ending.** Run [the audit](../audit/README.md) at least once a month. It reports a limit with less than 60 days left as drift, with the date it ends, and running the script on that project file again renews it for six months. By hand, send the second command again.

**One limit for a whole organization.** An organization's owner can limit all of its public repositories at once ([Limiting interactions in your organization](https://docs.github.com/en/communities/moderating-comments-and-conversations/limiting-interactions-in-your-organization)). `gh auth login` doesn't give `gh` the `admin:org` scope that the organization's limit takes, so add it first:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh auth refresh -h github.com -s admin:org

gh api -X PUT orgs/setdef/interaction-limits \
  -f limit=collaborators_only -f expiry=six_months
```
<!-- SPDX-SnippetEnd -->

To renew it, send the second command again. `gh api orgs/setdef/interaction-limits` shows when it ends. Setting it replaces the limits of the organization's repositories, and while it lasts, GitHub answers `409` to a limit set on one of them. GitHub doesn't apply it to the organization's members. The replacing and the `409` are in [REST API endpoints for organization interactions](https://docs.github.com/en/rest/interactions/orgs).

The script counts the organization's limit as right while it admits only collaborators and has at least 60 days left. Otherwise it prints a "To do" line with the two commands, and the audit counts it as drift. A personal account's limit, which covers all of the account's public repositories, works the same way. Signed in to `gh` as that account:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh auth refresh -h github.com -s user

gh api -X PUT user/interaction-limits \
  -f limit=collaborators_only -f expiry=six_months
```
<!-- SPDX-SnippetEnd -->

#### 5. Turn on private vulnerability reporting for a public repository

Every public setdef repository has private vulnerability reporting on. Issues are for collaborators, and the forum is public, so without it a person who finds a security problem has no private way to report it. With it on, GitHub shows a "Report a vulnerability" button on the repository's Advisories page, and the report reaches the maintainers without being public.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/private-vulnerability-reporting

gh api -X PUT repos/setdef/widget/private-vulnerability-reporting
```
<!-- SPDX-SnippetEnd -->

These are "Check if private vulnerability reporting is enabled for a repository" and "Enable private vulnerability reporting for a repository" in [REST API endpoints for repositories](https://docs.github.com/en/rest/repos/repos#check-if-private-vulnerability-reporting-is-enabled-for-a-repository). The first answers `200` with `{"enabled": true}` or `{"enabled": false}`, and it needs only read access to the repository's metadata. The second needs admin access to the repository, answers `204` with no content, and sets nothing else. Both answer `422` for a bad request. GitHub's page on configuring the feature says that "owners and administrators of public repositories" can turn it on ([Configuring private vulnerability reporting for a repository](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository)), and the REST page doesn't say what the endpoints do for a private repository. So the script asks only about a public repository, and leaves a private one alone and says nothing about it.

The script sends the `PUT` only when the answer is `enabled: false`. When GitHub answers `403` to the first call, the account may not read the setting, so the script prints a "To do" line that says it wasn't checked, and sends nothing. The audit prints the same line and doesn't count it as drift. In a dry run for a repository that doesn't exist yet, the script reads nothing, and prints the `PUT` it would send. When the `PUT` fails, the script prints the place in the web interface: Settings, then Advanced Security, then "Private vulnerability reporting".

#### 6. Protect published releases

Every setdef repository has immutable releases on. Once a release is published, GitHub keeps its assets as they were, and keeps its tag on the same commit for as long as the release exists. Without the setting, anyone with a token that may write the repository's contents can replace a published release's assets ([Immutable releases](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases)).

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/immutable-releases

gh api -X PUT repos/setdef/widget/immutable-releases
```
<!-- SPDX-SnippetEnd -->

These are "Check if immutable releases are enabled for a repository" and "Enable immutable releases" in [REST API endpoints for repositories](https://docs.github.com/en/rest/repos/repos#check-if-immutable-releases-are-enabled-for-a-repository). The first answers `200` with `{"enabled": true, "enforced_by_owner": false}` when the setting is on, and `404` when it is off, and it needs admin read access. The second needs admin access, and answers `204`. GitHub locks only the releases published after the setting is on ([Preventing changes to your releases](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes)). It locks prereleases too: you can still change whether an immutable release is marked as a prerelease, and the `immutable` field of each release in the [Releases API](https://docs.github.com/en/rest/releases/releases) says whether it is locked.

GitHub answers `404` to the first call for an account that isn't an admin of the repository, too, whether the setting is on or off. So the script asks only when `permissions.admin` is `true` in GitHub's answer for the repository (`gh api repos/setdef/widget`). For any other account it prints a "To do" line that says the setting wasn't checked, and sends nothing. The audit prints the same line and doesn't count it as drift. In a dry run for a repository that doesn't exist yet, the script reads nothing, and prints the `PUT` it would send. When the `PUT` fails, the script prints the place in the web interface: Settings, then Releases, then "Enable release immutability".

GitHub keeps release tags in place through two tag rulesets. setdef/Cutter's release workflow creates the tag of every release but one, so anyone who may push can still create a version tag. Version 1.0.0 is the one release a person makes ([setdef/Cutter#43](https://github.com/setdef/Cutter/issues/43)):

| Name | Tags | Rules | Who may bypass it |
| --- | --- | --- | --- |
| `Release tags` | `refs/tags/**/v[0-9]*` | `update`, `deletion` | no one |
| `Release 1.0.0` | `refs/tags/**/v1.0.0` | `creation`, `update`, `deletion` | the repository admin role |

Under a ruleset with the rule `creation`, `update`, or `deletion`, GitHub lets only the actors who may bypass the ruleset create, update, or delete a matching tag ([Available rules for rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)). GitHub matches a tag pattern with `File.fnmatch` and `File::FNM_PATHNAME`, so `*` doesn't match a `/` ([Using `fnmatch` syntax](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository#using-fnmatch-syntax)). A repository that holds several packages tags each one with a prefix, such as `ferro-url/v1.2.0`, so each pattern has `**/` before the version: with `File::FNM_PATHNAME`, `**/` matches any number of directories, none included ([`File.fnmatch`](https://docs.ruby-lang.org/en/master/File.html#method-c-fnmatch)). `refs/tags/**/v[0-9]*` matches `refs/tags/v1.2.0`, `refs/tags/ferro-url/v1.2.0`, and `refs/tags/a/b/v1.2.0`, and no tag whose last part doesn't begin with `v` and a digit, such as `refs/tags/vendor-2` or `refs/tags/tools/vendor-2`. Because `**/` also matches no folder at all, a tag without a prefix matches too ([Using `fnmatch` syntax](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository#using-fnmatch-syntax)). GitHub lets you list characters in square brackets but not complement the set with `^`, so the pattern lists the digits a version can begin with. `refs/tags/**/v1.0.0` matches `refs/tags/v1.0.0` and `refs/tags/invoice/v1.0.0`, and not `v1.0.0-rc.1` or `invoice/v1.0.0.1`. The patterns name no package, so no project needs a list of its packages. When several rulesets target one tag, GitHub applies the rules of all of them ([About rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)), so `v1.0.0` falls under both.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api 'repos/setdef/widget/rulesets?includes_parents=false&per_page=100'
gh api repos/setdef/widget/rulesets/RULESET_ID

gh api -X POST repos/setdef/widget/rulesets \
  -f 'name=Release tags' -f target=tag -f enforcement=active \
  -f 'conditions[ref_name][include][]=refs/tags/**/v[0-9]*' -f 'conditions[ref_name][exclude][]' \
  -f 'rules[][type]=update' -f 'rules[][type]=deletion' \
  -f 'bypass_actors[]'

gh api -X POST repos/setdef/widget/rulesets \
  -f 'name=Release 1.0.0' -f target=tag -f enforcement=active \
  -f 'conditions[ref_name][include][]=refs/tags/**/v1.0.0' -f 'conditions[ref_name][exclude][]' \
  -f 'rules[][type]=creation' -f 'rules[][type]=update' -f 'rules[][type]=deletion' \
  -F 'bypass_actors[][actor_id]=5' -f 'bypass_actors[][actor_type]=RepositoryRole' \
  -f 'bypass_actors[][bypass_mode]=always'
```
<!-- SPDX-SnippetEnd -->

These are "Get all repository rulesets", "Get a repository ruleset", and "Create a repository ruleset" in [REST API endpoints for rules](https://docs.github.com/en/rest/repos/rules). "Update a repository ruleset" is `gh api -X PUT repos/setdef/widget/rulesets/RULESET_ID` with the same fields as the `POST`. `RULESET_ID` is the `id` that the list gives for the ruleset. `includes_parents=false` leaves out the rulesets the repository gets from its organization. The list gives each ruleset's `id`, `name`, `target`, and `enforcement`, but not its conditions, rules, or bypass list, so the script reads each of the two rulesets it keeps by its `id`. `key[]=value` adds an item to an array, `key[]` sends an empty one, and `key[][subkey]=value` adds an object to an array, starting a new object when a key repeats ([`gh api`](https://cli.github.com/manual/gh_api)). REST takes the repository admin role as the bypass actor `"actor_type": "RepositoryRole"` with an `actor_id`, and GitHub's page doesn't list the ids; the script uses `5` for the admin role, the id that GitHub's own [`create-docs-ghes-version-repo.sh`](https://github.com/github/docs/blob/main/src/ghes-releases/scripts/deprecate/create-docs-ghes-version-repo.sh) gives as the bypass actor of its `main` ruleset. No GitHub documentation lists the role ids, but for a ruleset with this bypass actor, GitHub's settings page shows the bypass list as "Repository admin", a role, with "Always allow", on a personal account's repository too. After the first run, check that the bypass list of `Release 1.0.0` holds only the repository's admin role: open Settings, then Rules, then Rulesets, then `Release 1.0.0`, or run `gh api repos/setdef/widget/rulesets/RULESET_ID --jq .bypass_actors`, which prints one actor, with `actor_id` 5, `actor_type` `RepositoryRole`, and `bypass_mode` `always`.

The script finds its two rulesets by name:

- No ruleset has the name: the script creates one with the `POST`.
- A tag ruleset with the name that differs in its enforcement, tags, rules, or bypass list: the script replaces it with the `PUT`, sending every field. It compares rules by their `type` only.
- A ruleset with the name that targets branches or pushes: the script changes nothing, and prints a "To do" line that says to rename it. The audit counts it as drift.
- A tag ruleset with any other name: the script changes nothing, and prints a "To do" line that says to check that Cutter's release workflow may still create version tags under it. The audit prints the line and doesn't count it as drift.

The script deletes no ruleset. "Get all repository rulesets" lists `200`, `404`, and `500` as its answers, and doesn't say what makes it answer `404`. For a repository the script has just read, the script takes a `404` to mean that GitHub won't let the account list the rulesets: it prints a "To do" line that says the tag rulesets weren't checked, and sends nothing. The audit prints the same line and doesn't count it as drift. Anyone with read access to a repository can see its active rulesets, but GitHub returns `bypass_actors` "only if the user making the API request has write access to the ruleset". For any other account, the script can't check who may bypass `Release 1.0.0`: it prints a "To do" line that says so, and the audit doesn't count it as drift. When the `POST` or the `PUT` fails, the script prints the place in the web interface: Settings, then Rules, then Rulesets.

#### 7. Check the default branch and the stable branch

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api --paginate 'repos/setdef/widget/tags?per_page=100' --jq '.[].name'
gh api repos/setdef/widget/commits/refs/tags/v1.2.0 --jq .sha
gh api repos/setdef/widget/compare/refs/heads/stable...SHA --jq .status
gh api -X POST repos/setdef/widget/git/refs -f ref=refs/heads/stable -f sha=SHA
gh api -X PATCH repos/setdef/widget/git/refs/heads/stable -f sha=SHA -F force=false
gh api -X PATCH repos/setdef/widget -f default_branch=trunk
```
<!-- SPDX-SnippetEnd -->

The default branch is `trunk` before 1.0.0, because the latest work is what people use then. From 1.0.0 on it is `stable`, so the repository's front page on GitHub shows the release people install. Releases are tags on `trunk` either way, and `stable` is a branch that points at the latest release. The first command lists the repository's tags. A tag counts as 1.0.0 or later when it is exactly `vX.Y.Z` or `X.Y.Z` with X of 1 or more. A prerelease such as `v1.0.0-beta.1` doesn't count, since 1.0.0 isn't cut until its release is. The newest such tag is the one with the highest version by its numbers, so `v1.10.0` is newer than `v1.9.0`. The last `PATCH` sets `default_branch=stable` for such a repository, except when `stable` has diverged from the newest release.

For such a repository, the script first brings `stable` to the commit of the newest release tag. The second command prints that commit's SHA; for an annotated tag it is the commit the tag object points at. The script then acts on what the `stable` branch is:

- It has no `stable` branch: the script creates it with the `POST` ("Create a reference"), at that SHA.
- `stable` is behind that commit: the compare call answers `ahead` (`BASE...HEAD` is `refs/heads/stable...SHA`, so `SHA` is ahead of `stable`), and the script fast-forwards `stable` to the SHA with the first `PATCH` ("Update a reference"). GitHub says `force` "Indicates whether to force the update or to make sure the update is a fast-forward update", and that it defaults to `false`; the script sends `force=false` anyway, so GitHub rejects a move that isn't a fast-forward.
- `stable` is at that commit (`identical`) or past it (`behind`): the script changes nothing.
- `stable` and the commit each have commits the other lacks (`diverged`), for example after a release branch: the script moves nothing and prints a "To do" line that says to check by hand whether `stable` should be at the release. The script also leaves the default branch as it is, and when that isn't `stable`, the line says it was not changed. The audit counts it as drift.

When GitHub refuses the `POST` or the `PATCH`, the script prints GitHub's answer and the command to run by hand in a clone that has the tag: `git push origin 'v1.2.0^{commit}:refs/heads/stable'`. That push is a fast-forward only, so Git refuses it too when `stable` has diverged. GitHub documents the calls on its pages for [references](https://docs.github.com/en/rest/git/refs), [comparing commits](https://docs.github.com/en/rest/commits/commits#compare-two-commits), and [commits](https://docs.github.com/en/rest/commits/commits#get-a-commit), whose reference can be a full tag reference such as `refs/tags/v1.2.0` or a bare tag name such as `v1.2.0`. GitHub answers `422` to `tags/v1.2.0`, so the script sends the full form. The script compares the branch as `refs/heads/stable`, which can only be the branch, even when a tag is named `stable`.

GitHub's page on branches says that "this first branch in the repository is the default branch" ([About the default branch](https://docs.github.com/en/pull-requests/reference/branches#about-the-default-branch)), so the first push of `trunk` to an empty repository usually makes it the default, and the run after the push finds nothing to change. The script sends the default-branch call only when the default branch isn't the wanted one and `gh api repos/setdef/widget/branches/trunk` finds the branch (for `stable`, the script has just made sure it exists). Without a `trunk` branch, it prints the "To do" line that says to push `trunk`. For a repository with no branches yet, where GitHub's answer names a default branch that doesn't exist, such as `main`, the line says that the first branch pushed becomes the default, and that the next run checks it. For a repository whose default branch is another branch, it says which. When the local clone has no commit on `trunk` either, the line says to make the first commit before the push, with the commands, and to check first that `git status` lists no file that mustn't be public. GitHub's page on changing the default branch says the repository "must have more than one branch", and that an organization's rulesets can require an organization administrator ([Changing the default branch](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-branches-in-your-repository/changing-the-default-branch)). When the call fails, the script prints the place in the web interface: Settings, then "Default branch". To have new repositories in an organization start on `trunk`, an organization owner can set the organization's default branch name ([Managing the default branch name for repositories in your organization](https://docs.github.com/en/organizations/managing-organization-settings/managing-the-default-branch-name-for-repositories-in-your-organization)).

A repository set up by an earlier version of the script reaches this state in one run. A run changes only what differs, so a second run changes nothing.

#### 8. Set the collaborators' roles

For each account in `github.yml`, read its role, and set it when it differs:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/collaborators/widget-bot/permission --jq .role_name

gh api -X PUT repos/setdef/widget/collaborators/widget-bot -f permission=maintain
```
<!-- SPDX-SnippetEnd -->

These are "Get repository permissions for a user" and "Add a repository collaborator" in [REST API endpoints for collaborators](https://docs.github.com/en/rest/collaborators/collaborators). The `permission` field of the `PUT` takes `pull`, `triage`, `push`, `maintain`, `admin`, or the name of a custom role (the page also lists `moderate`, which `github.yml` doesn't take). The page says it is "Only valid on organization-owned repositories", and that its default is `push`. `role_name` in the answer is the role as GitHub reports it, with `pull` spelled `read` and `push` spelled `write`; the script compares with those names. GitHub answers the `PUT` with `201` and an invitation when the account isn't a collaborator yet and isn't a member of the organization, and the report says the account must accept it. It answers `204` when it adds or changes the role at once. When a `PUT` fails, the script prints the place to set the role by hand: Settings, Collaborators.

Before it sets any role, the script lists the open invitations (`gh api 'repos/setdef/widget/invitations?per_page=100'`, "List repository invitations" in [REST API endpoints for repository invitations](https://docs.github.com/en/rest/collaborators/invitations)). It leaves alone an account with an open invitation for the listed role, and says under "To do" that the account hasn't accepted it. GitHub lists invitations only for an account with admin rights, so for any other account the script reads a "forbidden" answer as no invitations. In the invitation list, the roles are `read`, `write`, `maintain`, `triage`, and `admin`.

GitHub gives a repository that a personal account owns two levels of access in place of roles, the owner's and a collaborator's. Its page on them says a collaborator can pull and push, and can't have read-only access to a private one ([Permission levels for a personal account repository](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/permission-levels-for-a-personal-account-repository)). GitHub reports the owner's `role_name` as `admin` and a collaborator's as `write`. The script tells the two kinds of owner apart by `owner.type` in GitHub's answer for the repository: `User` for a personal account, and `Organization` for an organization. In a dry run for a repository that doesn't exist yet, it asks `gh api users/OWNER --jq .type`. On a personal account's repository:

- For an account listed as `push`, the script sends the `PUT` with no `permission` field, and GitHub gives its default, `push`. A collaborator GitHub reports as `write` has the listed role, and gets no `PUT`.
- For the owner, listed as `admin`, there is nothing to set.
- For an account listed with any other role, or the owner listed with any role but `admin`, the script sends nothing, and prints a "To do" line that says why. The audit counts it as drift.

Then the script lists the repository's direct collaborators (`gh api 'repos/setdef/widget/collaborators?affiliation=direct&per_page=100'`, one page), and prints a "To do" line for each account that `github.yml` doesn't list, other than the account that runs the script and the owner of a personal account's repository. It removes no one. Remove an account under Settings, Collaborators.

#### 9. Give the repository what Cutter's GitHub App needs

setdef/Cutter's release and build-cop workflows push some refs as a GitHub App, which `register_app.rb` registers once for the organization ([Registering the GitHub App for CI](../register_app/README.md)). A repository whose workflows call them with the App needs settings in the repository too, under the names listed in Cutter's reference ([A GitHub App](https://github.com/setdef/Cutter/blob/trunk/docs/reference/release.md#a-github-app)). The script makes them only for a project file with `cutter_app: true`, and for any other project it neither makes nor reads them, nor reads `app_id` in `github.yml`.

The App's ID, `app_id` in `github.yml`, goes in the repository variable `RELEASE_APP_ID`. The workflow that calls Cutter's passes the ID in `with:`, which can read the `vars` context and not `secrets` ([Contexts reference](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts), the row for `jobs.<job_id>.with.<input_id>`):

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/actions/variables/RELEASE_APP_ID

gh api -X POST repos/setdef/widget/actions/variables -f name=RELEASE_APP_ID -f value=123456
gh api -X PATCH repos/setdef/widget/actions/variables/RELEASE_APP_ID -f value=123456
```
<!-- SPDX-SnippetEnd -->

These are "Get a repository variable", "Create a repository variable", and "Update a repository variable" in [REST API endpoints for GitHub Actions variables](https://docs.github.com/en/rest/actions/variables), which need collaborator access to the repository. The first answers `404` when there is no such variable, and the script then sends the `POST`. When the variable holds another value, the script sends the `PATCH`. When either fails, the script prints the place in the web interface: Settings, then Secrets and variables, then Actions, then Variables.

The App's private key goes in an environment named `release`, which Cutter's release job names through its `app-environment` input: a secret of an environment reaches only the jobs that name it ([Keep the key in an environment](https://github.com/setdef/Cutter/blob/trunk/docs/reference/build-cop.md#keep-the-key-in-an-environment)). The release job names it in every run, for `trunk`, a release branch, or a version tag, so the environment must hold up no run. The script gives it no required reviewer and no wait timer, and deployment rules that let exactly those refs use it, since GitHub matches each rule against the run's ref ([Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)):

| Type | Name pattern | Matches |
| --- | --- | --- |
| branch | `trunk` | `trunk` |
| branch | `**/release/*` | `release/1.0`, and a package's release branch, such as `invoice/release/1.0` |
| tag | `**/v[0-9]*` | every version tag, the pattern of the ruleset `Release tags` in [step 6](#6-protect-published-releases) |

GitHub matches these patterns with `File.fnmatch`, in which "Wildcard characters will not match `/`", so `**/` is there for the same reason as in the tag rulesets of step 6: a repository that holds several packages names their tags and release branches with a prefix. The tag pattern and the ruleset's come from one place in the script, so the two can't drift apart.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/environments/release
gh api 'repos/setdef/widget/environments/release/deployment-branch-policies?per_page=100'

gh api -X PUT repos/setdef/widget/environments/release \
  -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
gh api -X POST repos/setdef/widget/environments/release/deployment-branch-policies -f name=trunk -f type=branch
gh api -X POST repos/setdef/widget/environments/release/deployment-branch-policies -f 'name=**/release/*' -f type=branch
gh api -X POST repos/setdef/widget/environments/release/deployment-branch-policies -f 'name=**/v[0-9]*' -f type=tag
```
<!-- SPDX-SnippetEnd -->

These are "Get an environment" and "Create or update an environment" in [REST API endpoints for deployment environments](https://docs.github.com/en/rest/deployments/environments), and "List deployment branch policies" and "Create a deployment branch policy" in [REST API endpoints for deployment branch policies](https://docs.github.com/en/rest/deployments/branch-policies). The first answers `404` when there is no such environment, and the `PUT` then creates it. GitHub gives an environment's required reviewers and wait timer as items of its `protection_rules`, and `deployment_branch_policy` as `null` when every ref may use it. The script sends the `PUT` only when the environment is missing or one of these differs, with `-f 'reviewers[]'` when it has required reviewers, and `-F wait_timer=0` when it has a wait timer. It always sends `deployment_branch_policy`, since GitHub's page doesn't say what a `PUT` without it leaves. GitHub answers the `POST` with `404` while `custom_branch_policies` is `false`, which is why the `PUT` comes first. The script lists one page of up to 100 rules, and adds each one the table lists that is missing.

The script removes no rule. For a rule it doesn't add, such as one for `main`, it prints a "To do" line, and the audit counts it as drift: a job of any workflow that runs for such a ref and names the environment can read the key. When a call fails, the script prints the place in the web interface: Settings, then Environments, then `release`, where you clear Required reviewers and Wait timer, choose "Selected branches and tags" under Deployment branches and tags, and add the rules.

The App's private key goes in the environment's secret `RELEASE_APP_PRIVATE_KEY`, from where `app_key` in `github.yml` says `register_app.rb` saved it. The script stores it only when the environment lacks the secret, and never replaces one: GitHub never gives a secret's value back, so the script can't tell an older key from the right one. To replace the key, delete the secret in the repository's Settings, under Environments, `release`, and run the script again.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/environments/release/secrets/RELEASE_APP_PRIVATE_KEY

op read 'op://Private/Cutter for setdef/private key' |
  gh secret set RELEASE_APP_PRIVATE_KEY --env release --repo setdef/widget
```
<!-- SPDX-SnippetEnd -->

The first is "Get an environment secret" in [REST API endpoints for GitHub Actions secrets](https://docs.github.com/en/rest/actions/secrets), which answers `404` when the environment has no such secret, and needs collaborator access to the repository. GitHub takes a secret's value only encrypted with the repository's public key, and `gh secret set` encrypts it ([`gh secret set`](https://cli.github.com/manual/gh_secret_set)). Without `--body`, it reads the value from standard input, so the key is in no command's arguments and no environment variable: the script reads it with `op read` for `op_reference`, or from the file for `file`, and writes it to `gh`'s standard input. `gh` writes to your terminal, as it does when you type the command. Before `op read`, it says on standard error that it is about to read the App's private key from 1Password. It reads the key only when it is about to store it, so a dry run, and a run that finds the secret there, read no key.

Before it stores the key, the script checks that it looks like a private key in PEM form: it starts with `-----BEGIN ` and has at least three lines, one to start it, one to end it, and the base64 between them. When it doesn't, as when 1Password gives the key back on one line, the script stores nothing, stops with exit status 1, and, for `op_reference`, gives the line-count check of [Registering the GitHub App for CI](../register_app/README.md#register-the-app). It never prints the key. When `op read` or `gh secret set` fails, the script prints the place in the web interface: Settings, then Environments, then `release`, then Add secret under Environment secrets, where you paste the whole key.

1Password's approval of `op` expires after 10 minutes without an `op` command, or when 1Password locks ([1Password app integration security](https://www.1password.dev/cli/app-integration-security)), so 1Password may ask you to approve `op read`.

Last, the script checks that the App is installed on the repository. It adds nothing there ([Why a repository is added to a selected installation by hand](#why-a-repository-is-added-to-a-selected-installation-by-hand)). The usual installation covers all of the organization's repositories, and then nothing is left to do for the repository, so the script asks only the first command:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api 'orgs/setdef/installations?per_page=100'
```
<!-- SPDX-SnippetEnd -->

This is "List app installations for an organization" in [REST API endpoints for organizations](https://docs.github.com/en/rest/orgs/orgs#list-app-installations-for-an-organization), which needs an owner of the organization. It gives each installation's `id`, `app_id`, `repository_selection`, and `html_url`, the page that configures it. The script finds the installation whose `app_id` is `app_id` in `github.yml`:

- `repository_selection` is `all`: the App is on every repository of the organization, and the report says "Already: the App is installed on every repository of setdef". The script asks nothing more.
- No such installation: the script prints a "To do" line that says to install the App, and to check `app_id`. The audit counts it as drift.
- `repository_selection` is `selected`: the installation covers only the repositories someone picked, so the script lists them with a second command, and prints a "To do" line when the repository isn't among them.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api --paginate 'user/installations/INSTALLATION_ID/repositories?per_page=100' --jq '.repositories[].full_name'
```
<!-- SPDX-SnippetEnd -->

This is "List repositories accessible to the user access token" in [REST API endpoints for GitHub App installations](https://docs.github.com/en/rest/apps/installations#list-repositories-accessible-to-the-user-access-token), all pages. `INSTALLATION_ID` is the installation's `id`. When the list lacks the repository, in any letter case, the script prints a "To do" line with the installation's page, where you pick the repository under Repository access. The audit counts it as drift.

When GitHub answers either command with `403` or `404`, the script prints a "To do" line that says the installation wasn't checked, and the audit doesn't count it as drift. GitHub lists an organization's installations only to its owners, and the page of the second command lists, among fine-grained tokens, only a GitHub App's user access token.

#### 10. Publish a GitHub Pages site that a workflow builds

A project file with `pages: actions` declares that the repository publishes a GitHub Pages site, and that a GitHub Actions workflow builds and deploys it. The script makes the site's source that workflow: GitHub's REST API calls the build type `workflow`, and calls a site that GitHub builds from a branch `legacy`. The key declares only that. It doesn't write the workflow, set a custom domain, or turn HTTPS on or off. Without the key, the script doesn't read or change the Pages site.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/pages

gh api -X POST repos/setdef/widget/pages -f build_type=workflow
gh api -X PUT repos/setdef/widget/pages -f build_type=workflow
```
<!-- SPDX-SnippetEnd -->

These are "Get a GitHub Pages site", "Create a GitHub Pages site", and "Update information about a GitHub Pages site" in [REST API endpoints for GitHub Pages](https://docs.github.com/en/rest/pages/pages). The first answers `404` when the repository has no site, and the script then sends the `POST`. It answers `200` with the site's `build_type`, `legacy` or `workflow`, and when that isn't `workflow`, the script sends the `PUT`, which answers `204`. A site that a workflow builds is left alone. GitHub's answer still has a `source`, a branch and a path, for such a site, and the script ignores it. Both writes need an administrator or maintainer of the repository, or an account with the "manage GitHub Pages settings" permission, and take `build_type`, `legacy` or `workflow`. GitHub lists `source` as optional for the `POST`, and a workflow build takes its files from the workflow, so the script sends only `build_type`.

After the switch from a branch to a workflow, GitHub no longer publishes the branch, and the site changes only when a workflow deploys it. Add the workflow before you run the script on a repository whose site is live. When a call fails, the script prints the place in the web interface: Settings, then Pages, where you set Source to "GitHub Actions" ([Configuring a publishing source for your GitHub Pages site](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)).

The workflow deploys from the environment `github-pages`, the one that GitHub's Pages workflow templates and `actions/deploy-pages` use by default ([Using custom workflows with GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)). An environment can limit deployments to runs whose ref matches one of its deployment rules ([Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments#deployment-branches-and-tags)), so the script sets this one up as it sets up `release` for Cutter's GitHub App: it creates the environment when it is missing, lets only the refs its rules match use it, and adds the branch rule `trunk` and the tag rule `**/v[0-9]*`, the pattern of the `Release tags` ruleset, so that a project can publish its site from `trunk` or from the run that releases a version. It removes no rule, and says under "To do" when the environment has another, since a job of a run for that ref can publish the site:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/environments/github-pages
gh api "repos/setdef/widget/environments/github-pages/deployment-branch-policies?per_page=100"

gh api -X PUT repos/setdef/widget/environments/github-pages \
  -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
gh api -X POST repos/setdef/widget/environments/github-pages/deployment-branch-policies -f name=trunk -f type=branch
gh api -X POST repos/setdef/widget/environments/github-pages/deployment-branch-policies -f 'name=**/v[0-9]*' -f type=tag
```
<!-- SPDX-SnippetEnd -->

When a call fails, the script prints the place in the web interface: Settings, then Environments, `github-pages`, where you choose "Selected branches and tags" under Deployment branches and tags, and add the two rules.

#### 11. Limit which runs can push the project's gems

A project file with `rubygems: true` declares that the project publishes gems with setdef/Cutter, whose `rubygems.yml` workflow gets a key from RubyGems.org by [trusted publishing](https://guides.rubygems.org/trusted-publishing/). While the job that calls it is in no environment, every run of a workflow in the repository that calls it, on any branch or tag, can ask for a key. Cutter's guide [Let only some runs push](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/push-gems.md#let-only-some-runs-push) limits that with an environment named `rubygems`, which the script creates, or sets up when it exists. The script leaves it without a required reviewer or a wait timer, since each would hold every run of the job, and gives it these deployment rules:

| Type | Name pattern |
| --- | --- |
| branch | `trunk` |
| branch | `**/release/*` |
| tag | `**/v[0-9]*` |

They are the rules of the environment `release` in [step 9](#9-give-the-repository-what-cutters-github-app-needs). Where the guide says `release/*` and `v*`, these also match a package's prefixed branches and tags, such as `ferro-url/v1.0.0`.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/widget/environments/rubygems
gh api 'repos/setdef/widget/environments/rubygems/deployment-branch-policies?per_page=100'

gh api -X PUT repos/setdef/widget/environments/rubygems \
  -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
gh api -X POST repos/setdef/widget/environments/rubygems/deployment-branch-policies -f name=trunk -f type=branch
gh api -X POST repos/setdef/widget/environments/rubygems/deployment-branch-policies -f 'name=**/release/*' -f type=branch
gh api -X POST repos/setdef/widget/environments/rubygems/deployment-branch-policies -f 'name=**/v[0-9]*' -f type=tag
```
<!-- SPDX-SnippetEnd -->

These are the calls of step 9, and the script sends them under the same conditions: the `PUT` only when the environment is missing, lets every ref use it, or has a required reviewer, which adds `-f 'reviewers[]'`, or a wait timer, which adds `-F wait_timer=0`; then a `POST` for each rule that is missing. It never stores a secret in the environment or removes a rule, and it says under "To do" when the environment has a rule it doesn't add, since a job that runs for such a ref can push the gems. A branch that you allow for [a preview](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/push-gems.md#see-what-cutter-would-publish) is such a rule, so remove it afterward. When a call fails, the script prints the place in the web interface: Settings, then Environments, `rubygems`.

The environment limits nothing until the project uses it. In the project, follow Cutter's guide:

1. Add the job that calls `rubygems.yml`, when the CI workflow has none ([Call the RubyGems.org workflow](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/push-gems.md#call-the-rubygemsorg-workflow)).
2. Give the job the input `environment: rubygems`, run `cutter connect rubygems` again, and on RubyGems.org delete each gem's trusted publisher that has no environment ([Let only some runs push](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/push-gems.md#let-only-some-runs-push)). While that publisher is there, RubyGems.org still takes a job without the environment.

#### 12. Let releases go to a Homebrew tap or a Scoop bucket

A project file with `homebrew: true`, `scoop: true`, or both declares that the project publishes that way with setdef/Cutter, to a [Homebrew tap](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/publish-to-homebrew.md), the repository `homebrew-tap` of the project's owner, or a [Scoop bucket](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/publish-to-scoop.md), the repository `scoop-bucket`. Cutter's job pushes each release there with a deploy key, an SSH key that reaches that one repository. `cutter connect homebrew` and `cutter connect scoop` make the key, one for each project, and store it in the project as a secret. The script doesn't make a key or store a secret.

##### Allow deploy keys in the organization

An organization may not allow deploy keys, and a new one doesn't ([Restricting deploy keys in your organization](https://docs.github.com/en/organizations/managing-organization-settings/restricting-deploy-keys-in-your-organization)). When an organization owns the repository, the script allows them if they aren't allowed.

> [!WARNING]
> With deploy keys allowed, whoever administers a repository of the organization can add a key to that repository, and such a key doesn't end.

The script says that on standard error before it changes the setting. A personal account has no such setting.

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api orgs/setdef --jq .deploy_keys_enabled_for_repositories
gh api user/memberships/orgs/setdef --jq '.state, .role'

gh api -X PATCH orgs/setdef -F deploy_keys_enabled_for_repositories=true
```
<!-- SPDX-SnippetEnd -->

These are "Get an organization" and "Update an organization" in [REST API endpoints for organizations](https://docs.github.com/en/rest/orgs/orgs), and "Get an organization membership for the authenticated user" in [REST API endpoints for organization members](https://docs.github.com/en/rest/orgs/members#get-an-organization-membership-for-the-authenticated-user). Only an owner may send the `PATCH`. GitHub shows an organization's full details only to an owner, whose sign-in to `gh` has the scope `admin:org`, which `gh auth refresh -h github.com -s admin:org` adds. It can leave the setting out for other accounts, and its page doesn't say that a `false` it shows them is the real value. So the script acts on `false` only when the second call answers `active` and `admin`, which is an owner. Otherwise it prints a "To do" line that says the setting wasn't checked, with the command that allows deploy keys, and the audit doesn't count it as drift.

By hand, in the web interface: the organization's Settings, then Member privileges, then Deploy keys, then Enabled. When an enterprise owns the organization, a policy of the enterprise can keep the setting from changing. When the `PATCH` fails, the script prints the place and the command.

##### Set up the tap or the bucket before you connect

The tap and the bucket are repositories like any other, public, with no `forum` part. setdef's are described by [`projects/homebrew-tap.yml`](../../projects/homebrew-tap.yml) and [`projects/scoop-bucket.yml`](../../projects/scoop-bucket.yml). `cutter connect` makes a tap or bucket that is missing, without the settings this runbook gives a repository, and leaves one that exists as it is. So for a project with `homebrew: true` or `scoop: true`, the script asks for each one, and prints a "To do" line for a missing one:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api repos/setdef/homebrew-tap
gh api repos/setdef/scoop-bucket
```
<!-- SPDX-SnippetEnd -->

The audit leaves that line out. It reports a tap or bucket with a project file in `projects/` as drift when the repository doesn't exist.

Work in this order:

1. Give the project's file `homebrew: true`, `scoop: true`, or both, and run the script on it, which allows deploy keys when an organization owns the repository.
2. For each tap or bucket the owner doesn't have yet, write its project file, such as `projects/homebrew-tap.yml`, and set the repository up with this runbook: run the script, make the first commit, push `trunk`, and run the script again ([Set up the repository](#set-up-the-repository)). One tap or bucket can serve several projects.
3. Do what is left in the project, as Cutter's guides [Publish your program through Homebrew](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/publish-to-homebrew.md) and [Publish your program through Scoop](https://github.com/setdef/Cutter/blob/trunk/docs/how-to/publish-to-scoop.md) describe: attach the archives or zips to the releases, add the job to the CI workflow, run `cutter connect homebrew` or `cutter connect scoop` in the project's clone, and commit and push the job.

##### Check the deploy keys that may write

A deploy key that may write can change every file of its repository, it doesn't end, and the tag rulesets of [step 6](#6-protect-published-releases) don't keep it from pushing to the default branch. So for a project with `homebrew: true` or `scoop: true`, the script lists the repository's deploy keys, and prints a "To do" line for each one that may write. It removes none. The audit does the same on every repository it checks:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
gh api --paginate 'repos/setdef/widget/keys?per_page=100' --jq '.[] | select(.read_only | not) | .title | @json'
```
<!-- SPDX-SnippetEnd -->

This is "List deploy keys" in [REST API endpoints for deploy keys](https://docs.github.com/en/rest/deploy-keys/deploy-keys#list-deploy-keys). GitHub answers `404` to an account that isn't an admin of the repository, so for such an account both scripts print a "To do" line that says the keys weren't checked, and the audit doesn't count it as drift.

One kind of key that may write is expected: a key titled `Cutter, for the releases of OWNER/REPO` on a tap or bucket, where the project OWNER/REPO has a project file that says it publishes there, through Homebrew to the tap, or through Scoop to the bucket, of OWNER. `cutter connect` gives its keys [that title](https://github.com/setdef/Cutter/blob/trunk/docs/reference/cli.md#homebrew). The scripts read only the project files you give them: without one for OWNER/REPO, they print a "To do" line that says the key wasn't checked, and the audit doesn't count it as drift. To check the keys of a tap or bucket, give the audit the project files of the projects that publish there, or none, so that it reads every file in `projects/`.

To remove a key, delete it in the repository's Settings, under Deploy keys, or with "Delete a deploy key", `gh api -X DELETE repos/OWNER/NAME/keys/KEY_ID`, where `KEY_ID` is the `id` the list gives for the key.

#### 13. Ask the forum about the category

When the project file has a `forum` part and `github.yml` has a `forum_url`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
curl -sS --max-time 30 -o /dev/null -w '%{http_code}' https://forum.example.com/c/widget/show.json
```
<!-- SPDX-SnippetEnd -->

Before the request, the script prints `About to ask the forum whether the category widget exists` and the address on standard error, in a dry run too. It prints a "To do" line that points to the forum runbook when the forum answers anything but `200`, or when `curl` fails, which it does when the forum hasn't answered within 30 seconds. It sets nothing from the answer, so a forum that doesn't answer doesn't stop the run.

#### 14. Make the local clone

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
git init -b trunk ~/code/setdef/widget
git -C ~/code/setdef/widget remote add origin git@github.com:setdef/widget.git
```
<!-- SPDX-SnippetEnd -->

`git init` creates the folder when it is missing. The script checks for `.git` in the folder first, and runs `git init` only when there is none. In a folder that has one, it reads the branch and `origin`, and changes nothing but a missing `origin`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
git -C ~/code/setdef/widget branch --show-current
git -C ~/code/setdef/widget remote get-url origin
git -C ~/code/setdef/widget remote add origin git@github.com:setdef/widget.git   # only when origin is missing
```
<!-- SPDX-SnippetEnd -->

An `origin` is right when it is the same repository's address, in any form: `https://github.com/ORG/NAME`, `git@github.com:ORG/NAME`, or `ssh://git@github.com/ORG/NAME`, with or without `.git`, in any letter case. The script adds the SSH form.

It never renames or switches the branch. Before 1.0.0, when the branch isn't `trunk`, it prints a "To do" line with the command that puts the clone on `trunk`, and the audit counts it as drift. The command is `git -C PATH switch trunk` when the clone has a local `trunk`, `git -C PATH switch --track origin/trunk` when it has only `origin/trunk`, and a rename (shown here) when it has neither:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```text
To do: /Users/you/code/setdef/widget is on the branch main, not trunk. Rename it: git -C /Users/you/code/setdef/widget branch -m main trunk
```
<!-- SPDX-SnippetEnd -->

From 1.0.0 on, the script checks no branch of the clone, since work happens on `trunk` and `stable` points at the latest release, and a clone may be on either.

### Why this order

The script runs the steps in the order of [What the script does](#what-the-script-does), for these reasons:

1. The sign-in check comes just before the repository is created, the first change, so a refused run changes nothing.
2. The repository is created before anything that needs it.
3. The limit on comments, private vulnerability reporting, and the protection of releases come with the settings, and roles come after them, so a failed setting stops the script before it invites anyone.
4. What Cutter's GitHub App needs comes after the roles. The App's settings matter only to the project's release workflows, so a failure there leaves every setting the whole project depends on already made.
5. The Pages site comes after what the App needs, for the same reason: it matters only to a project that publishes one, and a failure there leaves every setting the whole project depends on already made.
6. The environment `rubygems` comes after the Pages site, for the same reason: it matters only to a project that publishes gems.
7. What a tap or bucket takes comes after the environment `rubygems`, for the same reason: it matters only to a project that publishes to one.
8. The forum check and the local clone come after the roles, so that a local problem, such as an `origin` that points elsewhere, doesn't stop the roles from being set.
9. The forum check comes after every change on GitHub, since it only reports.

### Why a repository is added to a selected installation by hand

An installation on all of the organization's repositories covers a new repository at once, so this section is about an installation on selected repositories. GitHub adds a repository to an App's installation with "Add a repository to an app installation", `PUT /user/installations/INSTALLATION_ID/repositories/REPOSITORY_ID`, which needs admin access to the repository ([REST API endpoints for GitHub App installations](https://docs.github.com/en/rest/apps/installations#add-a-repository-to-an-app-installation)). Its page lists the tokens it works with: a GitHub App's user access token, an installation access token, and a fine-grained personal access token with the repository permission "GitHub App installation repository access" set to write. `gh auth login` signs you in through your browser, which gives `gh` a token with OAuth scopes, such as `repo`, `read:org`, and `gist` ([`gh auth login`](https://cli.github.com/manual/gh_auth_login)). That is none of the three. So the script, which runs `gh` as you, checks the list of a selected installation and leaves adding the repository to you, on the installation's page.

### Why a limit that ends

GitHub's GraphQL API sets who can open issues and create pull requests, and its `UpdateRepositoryInput` has nothing for comments ([GraphQL schema](https://docs.github.com/public/fpt/schema.docs.graphql)). An interaction limit covers comments for a whole repository, and lasts six months at the longest. The audit reports one while it still has 60 days left, so a monthly run finds it before it ends.
