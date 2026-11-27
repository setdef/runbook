# runbook

Runbooks for setdef's infrastructure, with the scripts that carry them out. Each runbook is a folder whose `README.md` is the runbook, with its script beside it.

- [`forum/`](forum/README.md): setdef's Discourse forum.
- [`github/`](github/README.md): setdef's GitHub repositories.

Run the scripts with Ruby 3.2 or later. They use only the standard library. Each script's `--help` prints its manual, and `--dry-run` prints what it would do and changes nothing.

## Tests

```zsh
rake
```

The tests use Minitest and in-memory fakes of GitHub and Discourse. They never reach the network.
