# GitHub

Runbooks for setdef's GitHub repositories.

- [`new_repo_setup/`](new_repo_setup/README.md): create a repository with setdef's settings and collaborators, and a local folder whose `origin` points at it.

- [`audit/`](audit/README.md): check every project's repository against the same settings, and report drift.

The runbooks share `lib/` (the Ruby code), `test/`, and `github.example.yml` (the site config, which you copy to `github.yml`).
