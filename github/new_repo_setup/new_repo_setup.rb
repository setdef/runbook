#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# new_repo_setup - Set up a new setdef repository on GitHub and here
# ======================================================================
#
# SYNOPSIS
#     ruby github/new_repo_setup/new_repo_setup.rb [OPTIONS] ORG/NAME
#
# DESCRIPTION
#     Brings the repository ORG/NAME, on GitHub and in a local folder, to
#     the state setdef keeps its repositories in:
#
#     1. Creates the repository (gh repo create) when it does not exist.
#        --public or --private is required then, and --description is
#        used. An existing repository keeps its visibility; the script
#        says so when it differs from the option.
#     2. Turns off the wiki, Projects, and pull requests, and sets the
#        description when --description is given
#        (PATCH /repos/ORG/NAME, only for the settings that differ).
#     3. Limits who can open issues to collaborators, which is a lasting
#        setting with no expiry, through GraphQL's updateRepository
#        mutation (the REST API does not take it).
#     4. Makes trunk the default branch when the repository has a trunk
#        branch. A new repository has none until the first push, so the
#        script says to push trunk and run it again.
#     5. Runs git init -b trunk in the local folder when the folder is not
#        a Git repository, then adds origin, the repository's HTTPS URL.
#        An origin that points elsewhere is left alone and the script
#        exits with 1.
#
#     Running it again changes nothing and says "Nothing to change."
#     It says on standard error what it is about to run before each
#     command that changes something. Commands run without a shell.
#
# OPTIONS
#     --public          Create the repository as public
#     --private         Create the repository as private
#     --description TEXT
#                       The repository's description
#     --path DIR        The local folder (default: ~/Developer/ORG/NAME)
#     --gh COMMAND      The command to run instead of gh, with any leading
#                       arguments, split like a shell would split them
#                       and run without one (default: gh)
#     --discussions on|off
#                       Turn Discussions on or off. Without this option
#                       the script leaves Discussions as they are.
#     -n, --dry-run     Run the commands that only read, print each command
#                       that would change something, and change nothing
#     -h, --help        Print this page
#
# EXIT STATUS
#     0    The repository is set up (or, with --dry-run, would be)
#     1    A command failed, or origin points at another repository
#     2    Bad usage
#
# EXAMPLES
#     ruby github/new_repo_setup/new_repo_setup.rb --dry-run --public --description "A widget" setdef/widget
#     ruby github/new_repo_setup/new_repo_setup.rb --public --description "A widget" setdef/widget
#     ruby github/new_repo_setup/new_repo_setup.rb setdef/widget
# ======================================================================

require_relative "../lib/repo_setup"

exit RepoSetup::Cli.new(ARGV, help: RepoSetup::ManPage.new(__FILE__).to_s).run
