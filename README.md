# runbook

Runbooks for setdef's infrastructure, with the scripts that carry them out. Each runbook is a folder whose `README.md` is the runbook, with its script beside it.

- [`new_project/`](new_project/README.md): the order to run the others in for a new project, and the project file they share.
- [`forum/`](forum/README.md): setdef's Discourse forum.
- [`github/`](github/README.md): setdef's GitHub repositories.

The project files in [`projects/`](projects) each describe one project for the runbooks that read them.

Run the scripts with Ruby 3.2 or later. They use only the standard library. Each script's `--help` prints its manual, and `--dry-run` prints what it would do and changes nothing.

## Tests

```zsh
rake
```

The tests use Minitest and in-memory fakes of GitHub and Discourse. They never reach the network.
