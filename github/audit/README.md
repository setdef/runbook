# Checking repositories for drift

Compare every setdef repository with the settings that the new-repository script gives it, as [Setting up a new repository](../new_repo_setup/README.md) describes them, and report each difference. `github/audit/audit.rb` does the comparison, and changes nothing.

Setting a repository up once doesn't keep it set up. Anyone with admin access can change a repository's settings in GitHub's web interface or through the API, and the new-repository script finds the change only when someone runs it again on that repository. A repository that has drifted no longer has the settings every setdef project shares, such as issues that only collaborators can open. Run the audit at least once a month, to find each difference and to renew the [limit on comments](../new_repo_setup/README.md#limit-who-can-comment) before it ends.

## Before you start

- The GitHub CLI, `gh`, signed in to an account that can read each repository's settings and collaborators. The audit refuses no account, since it never creates a repository, so a read-only automation account works. Only an account with admin rights sees open invitations, immutable releases, the limit on who can comment, and deploy keys, though, and only an owner of the organization sees whether Cutter's GitHub App is installed on a repository or whether the organization allows deploy keys (see [What it checks](#what-it-checks)).
- Ruby 3.2 or later. The script uses only Ruby's standard library.
- The site file, `github/github.yml`, and one project file per repository in `projects/`, as [Setting up a new repository](../new_repo_setup/README.md#the-files) describes them.

## Check the repositories

1. Run the audit on every project file in `projects/`:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/audit/audit.rb
   ```
   <!-- SPDX-SnippetEnd -->

   To check only some, name their project files:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/audit/audit.rb projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

2. Read the report. For each repository, the audit prints one of three things:

   - `ORG/NAME: nothing has drifted.`
   - `ORG/NAME does not exist on GitHub`
   - the repository's name, followed by one indented line for each difference.

   Here `setdef/widget` has its wiki on, lets anyone open issues, and has a collaborator that `github.yml` doesn't list:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   setdef/widget
     Would change: turned the wiki off
     Would change: limited who can open issues to collaborators
     To do: carol has the role write, which github.yml doesn't list. Add carol to github.yml, or remove them under Settings, Collaborators. new_repo_setup.rb removes no one.
   ```
   <!-- SPDX-SnippetEnd -->

   A "Would change" line is what the new-repository script would change. A "To do" line is a difference that the script leaves to you, such as a collaborator that `github.yml` doesn't list, since the script removes no one. Under a repository's name, after any differences, the audit can also print reminders that are no drift, such as an invitation nobody has accepted yet, or `not checked: no local folder in github.yml`. They appear under `nothing has drifted.` too.

   The audit exits with status 0 when nothing has drifted, 1 when something has or a command fails or runs past its time limit ([Reference](#reference)), and 2 for bad usage or a bad site or project file.

3. Fix each "Would change" line by running the new-repository script on that project file:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/new_repo_setup/new_repo_setup.rb projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

4. Do what each "To do" line says. A clone on another branch than `trunk`, in a repository before 1.0.0, gets a line with the command that puts it on `trunk`, which you run yourself: `git -C PATH switch trunk` when the clone has a local `trunk`, `git -C PATH switch --track origin/trunk` when it has only `origin/trunk`, and `git -C PATH branch -m OLD trunk` when it has neither.

When you add a repository, add its project file to `projects/`, so that the audit covers it.

## Reference

`ruby github/audit/audit.rb --help` prints the script's manual, with every option and exit status. `--config FILE` reads another site file in place of `github/github.yml` (a relative path is taken from the current folder, and one that starts with `~/` from your home folder), and `--gh COMMAND` runs another command in place of `gh`, one that takes the same arguments. A line that says to run the new-repository script again gives the command with the `--config` and `--gh` you gave, the site file's path made absolute.

The audit runs each `gh` command as an argument array, without a shell, and gives it the time limit that [What the script does](../new_repo_setup/README.md#what-the-script-does) gives the new-repository script's commands. When a command runs longer, the audit kills it, stops, and exits with 1, saying which command ran past how many seconds.

### What it checks

The audit runs the new-repository script's comparison, through a runner that sends no write, so the two scripts can't disagree about what is right. For each repository, it checks that:

- the repository exists, and its visibility matches the project file;
- its description matches the project file, when the file has one;
- the wiki and Projects are off;
- with a `forum` part in the project file, pull requests and Discussions are off, and without one, Discussions are on (pull requests that are on, in a project without a `forum` part, are no drift);
- issues are on, and only collaborators can open them;
- a public repository has private vulnerability reporting on. When GitHub doesn't let the account read the setting, the audit prints a "To do" reminder that it wasn't checked, and counts nothing as drift. A private repository isn't asked;
- on a public repository, only collaborators can comment, under a limit with at least 60 days left, the repository's or its owner's ([why](../new_repo_setup/README.md#limit-who-can-comment)). The setting for who can open issues doesn't stop comments. Each line about a limit that exists gives the date it ends. When GitHub doesn't let the account read the limit, the audit prints a "To do" reminder that it wasn't checked, and counts nothing as drift. A private repository isn't asked;
- immutable releases are on. Only an admin of the repository can read the setting, so for any other account the audit prints a "To do" reminder that it wasn't checked, and counts nothing as drift ([why](../new_repo_setup/README.md#6-protect-published-releases));
- the tag rulesets `Release tags` and `Release 1.0.0` exist, with the tags, rules, and bypass list the new-repository script gives them. A ruleset with one of those names that targets branches or pushes is drift. Another tag ruleset is no drift, and the audit reminds you to check it. GitHub shows who may bypass a ruleset only to an account that may change it, so for any other account the audit reminds you that the bypass list of `Release 1.0.0` wasn't checked. When GitHub answers `404` to the list of the repository's rulesets, the audit reminds you that the tag rulesets weren't checked, and counts nothing as drift;
- the default branch is `trunk` before 1.0.0 and `stable` from 1.0.0 on, judged by the repository's tags ([why](../new_repo_setup/README.md#7-check-the-default-branch-and-the-stable-branch)). When there is no `trunk` branch, the line says to push one;
- from 1.0.0 on, `stable` is at the commit of the newest release tag, the tag with the highest version. A repository with no `stable` branch, or with one behind that commit, is drift, and the line says what the script would do: create the branch, or fast-forward it. A `stable` branch that is at that commit or past it is no drift. One that has diverged from it, for example after a release branch, is drift with a "To do" line that says to check by hand and, when the default branch isn't `stable`, says it was not changed;
- each account in `github.yml` has its listed role, and no one else holds a role on the repository itself. The account that runs the audit isn't reported, and neither is the owner of a personal account's repository. On a personal account's repository, a listed role other than `push`, or `admin` for its owner, is drift, since GitHub gives such a repository's collaborators no other role ([A personal account's repository](../new_repo_setup/README.md#a-personal-accounts-repository)). The audit reads one page of up to 100 direct collaborators;
- for a project file with `cutter_app: true`, the repository variable `RELEASE_APP_ID` holds `app_id` from `github.yml`, and the environment `release` exists, with no required reviewer, no wait timer, and only the deployment rules for `trunk`, the release branches, and the version tags that the new-repository script adds ([why](../new_repo_setup/README.md#9-give-the-repository-what-cutters-github-app-needs)). A rule the script doesn't add is drift. The environment has the secret `RELEASE_APP_PRIVATE_KEY`; GitHub never gives a secret's value back, so the audit checks only that it is there, and never reads `app_key` or the key. The App is installed on the repository: an installation on all of the organization's repositories is right, and one on selected repositories must list this repository. GitHub lists an organization's App installations only to its owners, so for any other account, or when GitHub won't list a selected installation's repositories, the audit prints a "To do" reminder that the installation wasn't checked, and counts nothing as drift. Without `app_id` in `github.yml`, the audit exits with 2;
- for a project file with `pages: actions`, the repository has a GitHub Pages site that a GitHub Actions workflow builds ([why](../new_repo_setup/README.md#10-publish-a-github-pages-site-that-a-workflow-builds)). A missing site, and a site that GitHub builds from a branch, are drift, and so is an environment `github-pages` that is missing, lets every ref use it, or lacks the deployment rules for `trunk` and the version tags that the new-repository script adds or has another. A project file without `pages` isn't checked, and whatever site its repository has is no drift;
- for a project file with `rubygems: true`, the environment `rubygems` exists, with no required reviewer, no wait timer, and only the deployment rules for `trunk`, the release branches, and the version tags that the new-repository script adds ([why](../new_repo_setup/README.md#11-limit-which-runs-can-push-the-projects-gems)). A rule the script doesn't add is drift. The audit checks the repository's settings only, not the project's workflow or its trusted publishers on RubyGems.org. A project file without `rubygems: true` isn't checked;
- for a project file with `homebrew: true` or `scoop: true`, the organization that owns the repository allows deploy keys ([why](../new_repo_setup/README.md#12-let-releases-go-to-a-homebrew-tap-or-a-scoop-bucket)). GitHub shows the setting only to an owner of the organization, so for any other account the audit prints a "To do" reminder that it wasn't checked, and counts nothing as drift;
- on every repository, no deploy key that may write is unaccounted for. The one kind expected is the key `cutter connect` makes, on a tap or bucket whose project has a project file that says it publishes there ([which keys](../new_repo_setup/README.md#check-the-deploy-keys-that-may-write)). Any other key that may write is drift, and the audit removes none. A key of a project whose file the audit wasn't given gets a "To do" reminder that it wasn't checked, and counts as no drift. GitHub shows the keys only to an admin of the repository, so for any other account the audit prints a "To do" reminder that they weren't checked;
- the clone that `github.yml` lists for the repository, under `local_folders` or `local_root`, is on the branch `trunk`, when the folder exists on this computer, is a Git repository, and the repository has no tag of 1.0.0 or later.

A listed account with an open invitation for its listed role is no drift, and the audit reminds you that the account hasn't accepted it. GitHub lists invitations only for an account with admin rights, so another account sees none, and the audit reports such a role as differing.

A clone's folder that doesn't exist on this computer is no drift, since the audit may run where the project was never cloned. For a repository with no folder in `github.yml`, the audit prints `not checked: no local folder in github.yml`.

### What it leaves alone

The audit changes nothing on GitHub or in any clone, and it doesn't ask the forum. To check a project's forum category, run the forum runbook's script ([Setting up a project's category on a Discourse forum](../../forum/new_project_setup/README.md)).
