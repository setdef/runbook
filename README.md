# runbook

Runbooks for setdef's infrastructure, with the scripts that carry them out. Each runbook is a folder whose `README.md` is the runbook, with its script beside it.

- [`new_project/`](new_project/README.md): the order to run the others in for a new project, and the project file they share.
- [`forum/`](forum/README.md): setdef's Discourse forum.
- [`github/`](github/README.md): setdef's GitHub repositories.

The project files in [`projects/`](projects) each describe one project for the runbooks that read them.

Run the scripts with Ruby 3.2 or later. They use only the standard library. Each script's `--help` prints its manual, and `--dry-run` prints what it would do and changes nothing.

## Tests

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
rake
```
<!-- SPDX-SnippetEnd -->

The tests use Minitest and in-memory fakes of GitHub and Discourse. They never reach the network.

## License

Copyright 2026 setdef. Three licenses apply, by kind of file:

- The code is [MIT](LICENSES/MIT.txt): the Ruby scripts, their tests, the `Rakefile`, and the example config and project files.
- The documentation is [CC BY 4.0](LICENSES/CC-BY-4.0.txt): every Markdown file.
- The code examples in the documentation are [MIT-0](LICENSES/MIT-0.txt): every fenced code block in a Markdown file. Copy them without attribution.

The project follows the [REUSE Specification](https://reuse.software/spec-3.3/). `REUSE.toml` gives each file's license, and `reuse lint` checks it.
