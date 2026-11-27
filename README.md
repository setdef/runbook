# runbook

Runbooks for setdef's infrastructure, with the scripts that carry them out.

## The forum

`forum/new_project_setup.md` is the runbook for giving a project a category on a Discourse forum, a category that takes questions, reports, and patches by email. `forum/new_project_setup.rb` does the steps through Discourse's API. The setup is idempotent: it creates the category only when it is missing, then sets its topic template, incoming address, and description.

Run it with Ruby 3.2 or later. It uses only the standard library.

```zsh
cp forum/forum.example.yml forum/forum.yml    # then edit it; Git ignores forum.yml
ruby forum/new_project_setup.rb --dry-run forum/projects/crosslint.yml
ruby forum/new_project_setup.rb forum/projects/crosslint.yml
```

`--dry-run` prints each request with the API key masked and sends nothing. `--help` prints the script's manual. The runbook explains the config files and the API calls.

To add a project, write a YAML file and two Markdown files in `forum/projects/`, as `crosslint.yml` shows.

## Tests

```zsh
rake
```

The tests use Minitest and a fake Discourse that lives in memory. They never reach the network.
