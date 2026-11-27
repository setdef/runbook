#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# new_repo_setup - Set up a new setdef repository on GitHub and here
# ======================================================================
#
# SYNOPSIS
#     ruby github/new_repo_setup/new_repo_setup.rb [OPTIONS] PROJECT_FILE
#
# DESCRIPTION
#     Brings the repository that PROJECT_FILE declares, on GitHub and in a
#     local folder, to the state setdef keeps its repositories in. The
#     settings follow from what the file declares, never from what exists
#     now, so the order of the runbooks does not change the result.
#
#     1. Stops with exit status 2 when gh is signed in as an account that
#        github.yml lists with a role below admin. GitHub makes whoever
#        creates a repository its admin, so a person's account runs this.
#     2. Creates the repository (gh repo create) when it does not exist,
#        with the visibility and description the file gives. An existing
#        repository keeps its visibility; the script says so when it
#        differs from the file.
#     3. Turns off the wiki and Projects, and sets the description when
#        the file gives one (PATCH /repos/ORG/NAME, only for the settings
#        that differ). When the file has a forum part, which means the
#        project takes patches and questions on the forum, it also turns
#        off pull requests. Without a forum part it leaves pull requests
#        as they are and says so.
#     4. Limits who can open issues to collaborators, which is a lasting
#        setting with no expiry, through GraphQL's updateRepository
#        mutation (the REST API does not take it). In the same call it
#        turns Discussions off when the file has a forum part, and on
#        when it has none.
#     5. Makes trunk the default branch when the repository has a trunk
#        branch. A new repository has none until the first push, so the
#        script says to push trunk and run it again.
#     6. Sets the role of each collaborator github.yml lists
#        (PUT /repos/ORG/NAME/collaborators/LOGIN), only where it
#        differs. It reports anyone else with a role under "To do" and
#        removes no one.
#     7. When the file has a forum part and github.yml has a forum_url,
#        asks the forum for the category (GET /c/SLUG/show.json) and
#        reports under "To do" when it does not answer 200. The answer
#        decides no setting and fails nothing.
#     8. Runs git init -b trunk in the local folder when the folder is not
#        a Git repository, then adds origin, the repository's SSH address
#        (git@github.com:ORG/NAME.git). An origin that names the same
#        repository in any form (https://github.com/ORG/NAME,
#        git@github.com:ORG/NAME, or ssh://git@github.com/ORG/NAME, with or
#        without .git, in any case) is right and left alone. An origin that
#        points elsewhere is left alone and the script exits with 1. When the folder is a Git repository on a branch
#        other than trunk, it prints a "To do" line with the command that
#        renames the branch (git -C PATH branch -m OLD trunk) and renames
#        nothing. It changes nothing else in an existing folder, whatever
#        its history.
#
#     Running it again changes nothing and says "Nothing to change."
#     It says on standard error what it is about to run before each
#     command that changes something. Commands run without a shell.
#
# FILES
#     PROJECT_FILE    YAML, one per project, shared with the other runbooks
#                     (see projects/crosslint.yml). Its github part holds
#                     repository (ORG/NAME), visibility (public or
#                     private), and description (optional). Its forum part,
#                     when present, holds slug, the forum category's slug;
#                     the script ignores the other forum keys.
#     github.yml      The site file (see github/github.example.yml):
#                     collaborators, a mapping of account name to role
#                     (pull, triage, push, maintain, or admin), and
#                     forum_url (optional), local_folders (a mapping of
#                     repository, ORG/NAME, to the local folder), and
#                     local_root (optional, holds ORG/NAME for a
#                     repository that local_folders leaves out). A path
#                     starts with / or ~/.
#
# OPTIONS
#     --config FILE     The site file (default: github.yml in the folder
#                       above this script's)
#     --path DIR        The local folder (default: the folder github.yml
#                       gives for the repository)
#     --gh COMMAND      The command to run instead of gh, with any leading
#                       arguments, split like a shell would split them
#                       and run without one (default: gh)
#     -n, --dry-run     Run the commands that only read, print each command
#                       that would change something, and change nothing
#     -h, --help        Print this page
#
# EXIT STATUS
#     0    The repository is set up (or, with --dry-run, would be)
#     1    A command failed, or origin points at another repository
#     2    Bad usage, no local folder (no --path, and none in github.yml),
#          a bad config or project file, or gh is signed in as an account
#          that github.yml lists with a role below admin
#
# EXAMPLES
#     ruby github/new_repo_setup/new_repo_setup.rb --dry-run projects/crosslint.yml
#     ruby github/new_repo_setup/new_repo_setup.rb projects/crosslint.yml
# ======================================================================

require_relative "../lib/repo_setup"

exit RepoSetup::Cli.new(
  ARGV,
  default_config: File.join(__dir__, "..", "github.yml"),
  help: RepoSetup::ManPage.new(__FILE__).to_s
).run
