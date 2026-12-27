# Setting up a new project

Set up a new setdef project: a repository on GitHub and, when the project takes its patches and questions on the forum, a category on the forum. setdef starts every project the same way, so that its collaborators find the same settings in each repository, people outside the project always have somewhere to ask a question, and the audit can check every project against the same settings. The scripts of two runbooks do the setting up, and both read one project file that describes the project. This runbook lists the order to run them in, and why.

The examples set up a project named Widget, with the repository `setdef/widget` and the forum category `widget`. Run every command from the root of the clone of this repository that holds your site files. Each script reads its site file, `github/github.yml` or `forum/forum.yml`, from the clone it runs from, and Git ignores both, so another clone or a Git worktree of this repository has none. If you write the project file in one, commit and push it, then pull it into the clone with the site files before you run a script, or give the site files' paths with the repository script's `--config` and the forum script's `--site`.

## Before you start

- What each of the two runbooks needs: [Setting up a new repository](../github/new_repo_setup/README.md#before-you-start), and, for a project on the forum, [Setting up a project's category on a Discourse forum](../forum/new_project_setup/README.md#before-you-start).
- The site files each of them reads, `github/github.yml` and `forum/forum.yml`, copied from their `.example.yml` files and edited, as step 1 of each runbook says. Site files that already exist need one check for a new project: `github/github.yml` needs a folder for the clone, either `local_root`, the folder that holds the clone of `setdef/widget` at `setdef/widget`, or an entry for `setdef/widget` under `local_folders` ([The files](../github/new_repo_setup/README.md#the-files)). With neither, the repository script exits with status 2 before it changes anything, unless you give the folder with `--path`. `forum/forum.yml` needs nothing for a new project.

## Set up the project

1. Write the project file, `projects/widget.yml`. The `github` part describes the repository. Add a `forum` part when the project takes its patches and questions on the forum, and leave it out otherwise:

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
     name: Widget
     slug: widget
     color: "A2C93E"
     text_color: "000000"
     style: emoji
     emoji: link
     about: widget/about.md
     template: widget/template.md
   ```
   <!-- SPDX-SnippetEnd -->

   With a `forum` part, also write the two Markdown files it lists, `projects/widget/about.md` and `projects/widget/template.md`. The forum runbook describes the `forum` part and both files, and the repository runbook describes the `github` part.

2. Create the repository with [Setting up a new repository](../github/new_repo_setup/README.md), through its first run of the script. A person runs it, signed in to `gh` with their account, so that no automation account becomes the repository's admin. For a public repository, the script also lets only collaborators comment, with a limit that GitHub ends after six months, so [run the audit](../github/audit/README.md) at least once a month from then on ([Limit who can comment](../github/new_repo_setup/README.md#limit-who-can-comment)).

   The script also makes the repository's local clone, an empty one whose `origin` is the repository, and later steps call that folder the clone. It makes the clone in `--path`, when you give one. Otherwise it uses the folder that `local_folders` lists for `setdef/widget`, and failing that `local_root/setdef/widget`, which is `~/code/setdef/widget` when `local_root` is `~/code` ([The files](../github/new_repo_setup/README.md#the-files)).

3. For a project with a `forum` part, create the category with [Setting up a project's category on a Discourse forum](../forum/new_project_setup/README.md), through step 4 of its "Set up the category".

4. Make the first commit in the clone, push `trunk`, and run the repository script again, so that it checks that `trunk` is the default branch and sets it if not (steps 5 and 6 of [Set up the repository](../github/new_repo_setup/README.md#set-up-the-repository)). The push needs the commit first. Before the commit, check that `git status` lists no file that mustn't be public, and put the private files that a project keeps beside its code in `.git/info/exclude`.

5. For a project with a `forum` part, make a second commit in the clone, and don't push it. It is the test patch, so make it one worth having, such as a commit that links the category from the project's README, which the forum runbook's [Afterward](../forum/new_project_setup/README.md#afterward) asks for anyway. Send it to the category, and apply it (steps 5 and 6 of [Set up the category](../forum/new_project_setup/README.md#set-up-the-category)). Its optional step 7 checks that the category takes mail from an address with no forum account.

This order needs the least rework. The repository comes first, because its clone is where the first commit and the test patch come from. The category comes before the test patch, because the category's incoming address is where the patch goes. The test patch is a second commit, after the first commit is pushed, because you apply it, in the forum runbook, by moving the branch back to `origin/trunk` and running `git am` there: the commit you send has to be one that `origin/trunk` doesn't have yet.

## Afterward

- When the project's workflows use setdef/Cutter's GitHub App, give its project file `cutter_app: true`, and the new-repository script gives the repository what the App needs ([step 9](../github/new_repo_setup/README.md#9-give-the-repository-what-cutters-github-app-needs)). When the App's installation covers all of the organization's repositories, there is nothing more to do. When it covers only selected repositories, the script can't add the repository to it, so its report says under "To do" where to add it by hand, as the end of [Why only the repositories that use it](../github/register_app/README.md#why-only-the-repositories-that-use-it) also says. When you registered the App, you picked from the repositories that existed then.
- When the project publishes a GitHub Pages site that a GitHub Actions workflow builds and deploys, give its project file `pages: actions`, and the new-repository script makes the site's source that workflow ([step 10](../github/new_repo_setup/README.md#10-publish-a-github-pages-site-that-a-workflow-builds)). Add the workflow before you run the script on a repository whose site is live.
- When the project publishes gems with setdef/Cutter, give its project file `rubygems: true`, and the new-repository script sets up the environment `rubygems`. Then have the publishing job use it ([step 11](../github/new_repo_setup/README.md#11-limit-which-runs-can-push-the-projects-gems)).
- When the project publishes through Homebrew or Scoop with setdef/Cutter, give its project file `homebrew: true`, `scoop: true`, or both, and the new-repository script allows deploy keys in the organization and says when the tap or the bucket is missing. Set up a missing one with this runbook before you run `cutter connect` ([step 12](../github/new_repo_setup/README.md#12-let-releases-go-to-a-homebrew-tap-or-a-scoop-bucket)).
- Run [Checking repositories for drift](../github/audit/README.md) from time to time. Its script checks every project file in `projects/`, this one included.

## Reference

### The project files

Each project has one YAML file in `projects/`, named for the project, and, with a `forum` part, a folder of the same name with its two Markdown files:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```text
projects/
  widget.yml
  widget/
    about.md
    template.md
```
<!-- SPDX-SnippetEnd -->

Each script reads one part of the YAML file and ignores the other, except that the repository script also reads the `forum` part's `slug`, and the forum script reads the `github` part's `repository`. Both use those only to report.

### Two settings that follow from the project file

The repository script sets two of the repository's settings from whether the project file has a `forum` part:

- With a `forum` part, pull requests and Discussions are off, since patches and questions go to the forum.
- Without one, Discussions are on, and pull requests stay as they are.

### Either order ends in the same state

Each script takes its settings from the project file, and asks about what the other has made only to report it:

- If you run the forum script first, the repository script finds the category and says nothing about it.
- If you run the repository script first, it prints a "To do" line that says to run the forum setup, and the repository's settings are already right.
- If you run the forum script before the repository exists, it prints a "To do" line that says to run the repository setup, and the category is already right.

Neither script fails because of the other. The forum script's check sends no key, and GitHub answers 404 for a private repository to a request with no key, so for a private repository that script's "To do" line can be a false alarm.
