# GitHub

Runbooks for setdef's GitHub repositories. setdef gives every repository the same settings and collaborators, so that someone who works on one project finds the same settings, roles, and default branch in the next. One runbook's script sets a repository up that way, and another's checks every repository later for settings that someone has changed by hand. A third runbook's script registers, once for the organization, the GitHub App that setdef/Cutter uses.

- [Setting up a new repository](new_repo_setup/README.md): create a repository with setdef's settings and collaborators, and a local clone whose `origin` is the repository.
- [Checking repositories for drift](audit/README.md): compare every project's repository with the same settings, and report each difference.
- [Registering the GitHub App for CI](register_app/README.md): register the GitHub App that setdef/Cutter uses, save its private key in 1Password or in a file, and install the App on the repositories that use it.

This folder also holds:

- `github.example.yml`, the site file to copy to `github.yml`, which Git ignores;
- `lib/`, the Ruby code the scripts share, and `test/`, its tests.

The project files the scripts read are in [`../projects/`](../projects), one YAML file per project, shared with the forum runbook.
