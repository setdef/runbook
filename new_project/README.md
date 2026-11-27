# Setting up a new project

A new setdef project needs a repository on GitHub and, when it takes patches and questions on the forum, a category on the forum. Two runbooks do the work, and one project file tells both what the project is.

The examples use a project named `widget` in the organization `setdef`.

## Write the project file

Write `projects/widget.yml`. The `github` part describes the repository. Add a `forum` part when the project takes its patches and questions on the forum, and leave it out otherwise:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```yaml
github:
  repository: setdef/widget
  visibility: public
forum:
  name: Widget
  slug: widget
  color: A2C93E
  text_color: "000000"
  style: emoji
  emoji: link
  about: widget/about.md
  template: widget/template.md
```
<!-- SPDX-SnippetEnd -->

Each runbook reads one part and ignores the other. The `forum` part's `about` and `template` entries give the paths of two Markdown files, relative to the folder of the YAML file.

Whether the file has a `forum` part sets two settings of the repository, and neither runbook asks the other what exists now:

- With a `forum` part, pull requests and Discussions are off, since patches and questions go to the forum.
- Without one, Discussions are on and pull requests stay as they are.

## Run the runbooks

1. Create the repository with [Setting up a new repository](../github/new_repo_setup/README.md). A person does this, signed in to `gh` with their account, so that an automation account never becomes the repository's admin.
2. Create the forum category with [Setting up a project's category on a Discourse forum](../forum/new_project_setup/README.md).
3. Send a test patch by email to the category, as that runbook's "Send a test patch" describes. Do this last, since it needs the category, and a clone of the repository to send from.
4. Make the first commit, push `trunk`, and run the repository script again, so that it makes `trunk` the default branch.

This order needs the least rework. The repository comes first because a clone is what you send the test patch from, and the first push needs the repository. The forum comes second because its category is the address the test patch goes to.

## Either order ends in the same state

Each script takes its settings from the project file and uses what the other has made only to report. If you run the forum script first, the repository script finds the category and says nothing. If you run the repository script first, it prints a "To do" line that says to run the forum setup, and the repository's settings are already right. If you run the forum script before the repository exists, it prints a "To do" line that says to run the repository setup, and the category is already right. Neither script fails because of the other.

A private repository answers `404` to the forum script's unauthenticated check, so that script's "To do" line for a private repository can be a false alarm.

## Check for drift later

GitHub never reports that a repository's settings have changed. Run [Checking repositories for drift](../github/audit/README.md) from time to time.
