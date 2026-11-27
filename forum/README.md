# The forum

Runbooks for a Discourse forum where setdef's projects take questions, problem reports, and patches by email. For a project with a category there, the category is the one place where people outside the project can write to it. setdef sets every category up the same way, with a script, so that Discourse takes mail for each one from people who have no forum account.

- [Setting up a project's category on a Discourse forum](new_project_setup/README.md): give a project a category that takes questions, reports, and patches by email, with a script that sets it up.

This folder also holds:

- `forum.example.yml`, the site file to copy to `forum.yml`, which Git ignores;
- `lib/`, the Ruby code the scripts share, and `test/`, its tests.

The project files the scripts read are in [`../projects/`](../projects), one YAML file and two Markdown files per project, shared with the GitHub runbooks.
