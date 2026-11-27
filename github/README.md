# GitHub

Runbooks for setdef's GitHub repositories.

- [Setting up a new repository](new_repo_setup/README.md): create a repository with setdef's settings and collaborators, and a local clone whose `origin` is the repository.
- [Checking repositories for drift](audit/README.md): compare every project's repository with the same settings, and report each difference.

This folder also holds:

- `github.example.yml`, the site file to copy to `github.yml`, which Git ignores;
- `lib/`, the Ruby code the two scripts share, and `test/`, its tests.

The project files the scripts read are in [`../projects/`](../projects), one YAML file per project, shared with the forum runbook.
