<!-- ONLY HUMANS MAY EDIT THIS FILE! -->

# Working on the runbooks

These are the working rules for everyone who changes this repository: people, and the AI agents they run. They are the project's shared rules, so they apply to every contributor, humans and AI agents alike.

## The Tao of runbook

Running setdef's projects takes steps that someone has to get right every time: making a repository, opening a category on the forum, cutting a release. What setdef learns about those steps belongs somewhere more lasting than one person's memory or one conversation with an agent. Each runbook says how to do one of them and why, and its script carries it out the same way for whoever does the work. Code that every project runs belongs in a shared library; a runbook is for what people do to the projects.

## What the project is

The repository holds setdef's runbooks and the Ruby scripts that carry them out. A runbook is a Markdown file, the `README.md` of its folder; the script sits beside it.

Write the repository's name as `runbook`, in lowercase.

## Committing to the trunk

The project practices trunk-based development. Its trunk is `trunk`.

- **Run the tests** with `rake` from the repository's root, on Ruby 3.2 or later. The tests use in-memory fakes of GitHub and Discourse and never reach the network.
- **When a push is refused because `trunk` moved,** read the diff, rebase, run the gate again if risky, and push again. Read the diff every time, even when the incoming commit messages look unrelated: two changes can rebase cleanly and still break each other.
- **After you push, wait for nothing.** Don't watch a CI run or poll for its result. Check work before the push, not after it.
- **Keep every commit working.** When a goal takes several commits, hide the unfinished code behind a feature flag or build it by branch by abstraction, and land it in slices.
- **Every agent lands the commits it wrote immediately.** It commits them to `trunk` and, once the repository has a remote, pushes them at once. Nobody collects other agents' commits to land them, nobody sets a landing order or asks others to stop pushing, and nobody keeps working with gate-passing unpushed commits.
- **Fix or quarantine a flaky test right away,** recording the reason, instead of rerunning it until it passes. Never delete or disable a test to make the build faster.
- **Review after landing.** Review never blocks a commit that passes the gate, because follow-up commits and reverts handle feedback.

## Spikes

A spike, prototype, or probe is throwaway code. It never reaches `trunk`, and nobody pushes it anywhere else either. When it's done and you've [written things down](#writing-things-down) delete the spike. Write production code afresh after the decision, and never grow it from a spike.

## Commit messages

Write every commit message in the [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) format: `<type>(<scope>): <description>`, or `<type>: <description>` with no scope.

- The type is one of `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, or `revert`, in lowercase.
- The scope is optional. It is the part of the code the change affects, in lowercase, such as `forum` or `github`.
- The description is a short summary in the imperative mood ("add", not "added" or "adds"), with no period at the end.
- A body, after a blank line, explains why this implementation was chosen over others. It never re-states the diff or explains anything obvious from reading the patch.
- A breaking change has a `BREAKING CHANGE: <description>` footer.
- An agent commit has a `Co-authored-by: <model-and-version>` footer.

For example: `feat(github): add an audit that reports drift`, or `docs: describe the project file`.

## Writing code

- **Get each fact from its source.** Run the tool, read the current documentation or source, or read a run's result. This matters most for facts that depend on a version, such as the flags of the `gh` command, the GitHub and Discourse APIs, or how Ruby behaves in a given version, because memory about a dependency goes stale, especially for projects that change often. Never pass on an AI agent's or a tool's claim as fact without checking it, and say which facts you checked and which you didn't.
- **Prefer Ruby's standard library and bundled gems, and use Minitest.**
- **Reuse before you build.** The project carries as little code as it can. Before you write a parser, protocol, server, format reader, cryptographic primitive, or anything else of that kind, look for reliable code that already exists in Ruby's standard library and bundled gems. The repository has no Gemfile, so any other gem needs the maintainer's permission. Code written for this repository in place of a library needs a written reason.
- **Code is a liability.** The more code the project carries, the more can go wrong and the harder it is to maintain.
- **Improve software design** according to the Boy Scout Rule, with refactorings in separate commits before implementation. Make the change easy (warning: this may be hard), then make the easy change.
- **TDD tests every change in behavior.** Confirm that each new test fails without the change: a test that passes either way proves nothing.
- **Test against fakes.** A test uses the in-memory fakes of GitHub and Discourse and never reaches the network or changes a real system.
- **Give every script a `--help` manual and a `--dry-run`.** `--help` prints the manual, and `--dry-run` prints what the script would do and changes nothing.
- **Update the user documentation** in the same commit as a change to anything users see: the runbook's `README.md` and the script's `--help` manual. Watch your prose style, and use best practices for developer docs.
- **Write the doc comment** for every public class, module, and method directly above it in the `.rb` file. Don't leave commented-out code, history notes, or decorative divider comments in the source.
- **Comment why, not what.** Rename a variable or extract a method instead of explaining unclear code. Write a comment for a reason the code can't show, such as a constraint from outside the project or the choice of an algorithm.

## Writing things down

Record these where the next contributor will find it. (What lives only in a chat, or on one machine, gets lost.) Write each thing in its home, and nowhere else:

| What | Where |
| - | - |
| Requirements: what a runbook does for the person who carries it out | The runbook's `README.md` |
| Contract: what a caller can rely on | Doc comments; the script's `--help` manual |
| Behavior: what the code does | Tests |

- **Decide a design at the last responsible moment,** while building it, with the facts in hand, then record it as it is. Never write a design, or a behavior, ahead of the code.
- **A doc comment describes the contract from the caller's side,** never how the code does the work inside.
- **Check a fact at its source before anything rests on it,** on the platform it's about. A decision that rests on an unchecked fact waits.
- **Record a fact found before its design exists as a fact, not a decision:** what was spiked or checked, how, on which platform and version, and the result. It waits in the `README.md` of the runbook it constrains.

## Security

The scripts call the GitHub and Discourse APIs with credentials and change real systems, so treat every path, setting, and line of output that comes from a config file, a project file, or a remote system as untrusted input.

- Start a subprocess with an array of arguments, never a single string a shell would parse.
- Build file paths from parts with `File.join` or `Pathname`, and check that a path built from outside input stays inside the directory you meant it for.
- Never hardcode a secret, such as an API key. Take a secret from a file or standard input, never from a flag or an environment variable: the system shows every process's arguments to other users in its process listing, and every child process inherits the environment. A script reads a secret from a file that only its owner can read, or from the standard output of the command the config file lists. Never print a secret.
- Give every network request a time limit, so that no command waits on the network forever.
- Never call `Marshal.load` or `YAML.unsafe_load` on data from outside the process.
- Keep config files that hold local settings out of Git: `forum/forum.yml` and `github/github.yml` are ignored, and each has a committed `.example.yml`.
- Commits, issues, comments, docs, and code contain only what anyone could find in public sources. Never put in them your machine's names, paths, or hardware, or anything said in a private conversation, and never quote a person from one.

## Quality gates

`rake` runs the tests. Every change has to pass it, with zero failures, zero errors, and zero skips. When a change fails a gate, fix the change; never turn off a check or exclude code to get it through.

When a gate pushes the design, it's actually pushing you to remember OOA&D & OOP best practices. Gates properly flag bad code, but their suggestions are naive. Don't game them or comply naively; take responsibility for the object design improving over time.

### What the maintainer decides

Ask the maintainer before you change any of these:

- product scope
- licensing
- significant changes to UX/DX (commands, flags, environment variables, file formats, etc).

## Copyright and licenses

Licensing is the maintainer's decision. Don't copy a file or code from another project without the maintainer's permission.

The project follows the [REUSE Specification](https://reuse.software/spec-3.3/). The code is MIT: the Ruby scripts, their tests, the `Rakefile`, and the example config and project files. The documentation is CC BY 4.0: every Markdown file. The examples in the documentation are MIT-0: put every fenced code block in a Markdown file between SPDX snippet comments that give `MIT-0` and the copyright `2026 setdef`, in the form the existing blocks use. SPDX headers in files are only for content under a copyleft or share-alike license, so the project's files have none. `REUSE.toml` holds the license information for them. Run `reuse lint` before you push, and install `reuse` outside the repository (for example, `uv tool run reuse lint`).

Code ported from another project (an algorithm translated into Ruby, a table, a regex, etc.), as opposed to code only inspired by it, goes between `# SPDX-SnippetBegin` and `# SPDX-SnippetEnd` comments in its file. Inside them, give the upstream license as `SPDX-License-Identifier`, the upstream copyright as `SPDX-SnippetCopyrightText`, and an `SPDX-SnippetComment` that gives the upstream project's name and file and says what the port changed.
