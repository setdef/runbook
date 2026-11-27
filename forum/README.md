# The forum

Runbooks for a Discourse forum where setdef's projects take questions, problem reports, and patches by email.

- [Setting up a project's category on a Discourse forum](new_project_setup/README.md): give a project a category that takes questions, reports, and patches by email, with a script that sets it up.

This folder also holds:

- `forum.example.yml`, the site file to copy to `forum.yml`, which Git ignores;
- `lib/`, the Ruby code the scripts share, and `test/`, its tests.

The project files the scripts read are in [`../projects/`](../projects), one YAML file and two Markdown files per project, shared with the GitHub runbooks.
