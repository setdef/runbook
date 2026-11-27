# Security policy

## Report a vulnerability privately

Report a vulnerability in runbook through GitHub's private vulnerability reporting, never in the repository's [Discussions](https://github.com/setdef/runbook/discussions), in an email thread, or anywhere else others can read it:

1. Open [the repository's Security tab](https://github.com/setdef/runbook/security) and choose **Report a vulnerability**, or go straight to [a new private advisory](https://github.com/setdef/runbook/security/advisories/new).
2. Fill in the form. Only the project's maintainers can see what you send.

If you aren't sure that a problem is a vulnerability, report it privately anyway.

## What to include

- The commit you're on, from `git rev-parse HEAD`.
- Your system: its operating system, and the versions of the tools the runbook you ran uses.
- How to reproduce the problem: the script or command you ran, the site and project files you gave it with any secrets removed, and what happened.

## Which versions get fixes

runbook has no releases, and its README makes no promise that an earlier commit gets a fix. A fix lands on `trunk`, so pull `trunk` to get it.
