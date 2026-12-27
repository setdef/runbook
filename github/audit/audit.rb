#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# audit - Check setdef's repositories on GitHub for drift
# ======================================================================
#
# SYNOPSIS
#     ruby github/audit/audit.rb [OPTIONS] [PROJECT_FILE...]
#
# DESCRIPTION
#     Compares the repository that each PROJECT_FILE declares with the
#     state new_repo_setup.rb brings a repository to, and reports each
#     difference. It uses the same code to read and to compare, so the two
#     scripts cannot disagree about what is correct, and it sends no write
#     to GitHub: it changes nothing. For each repository it reports:
#
#     - a repository that does not exist
#     - a visibility or a description that differs from the project
#       file (a description only when the file has one)
#     - the wiki, Projects, issues, pull requests (only for a project
#       with a forum part), Discussions, and the issue creation policy,
#       when they differ
#     - private vulnerability reporting that is off for a public
#       repository. When GitHub does not let the account read it, the
#       audit says so under "To do" and does not call it drift.
#     - a public repository whose comments are open to more than
#       collaborators, or whose interaction limit, its own or its
#       owner's, has less than 60 days left, with the date the limit
#       ends. The setting for who can open issues doesn't stop comments.
#       A limit ends after six months at most, so run the audit at least
#       once a month. Only an admin of the repository can read the limit,
#       so for any other account the audit says under "To do" that it
#       was not checked, and does not call it drift.
#     - immutable releases that are off. Only an admin of the
#       repository can read the setting, so for any other account the
#       audit says under "To do" that it was not checked, and does not
#       call it drift.
#     - a tag ruleset, "Release tags" or "Release 1.0.0", that is missing
#       or differs, and a ruleset with either name that does not target
#       tags. When GitHub does not let the account list the rulesets, the
#       audit says so under "To do" and does not call it drift.
#     - a default branch that is not trunk: when the repository has a
#       trunk branch, the change the setup would make, and when it has
#       none, a "To do" line that says to push trunk
#     - each collaborator whose role differs from github.yml
#     - each collaborator that github.yml does not list (the account gh is
#       signed in as is not reported)
#     - for a project whose file has cutter_app: true, a repository
#       variable RELEASE_APP_ID that is missing or differs from app_id
#       in github.yml, and an environment release that is missing, has a
#       required reviewer or a wait timer, lets every ref use it, lacks
#       a deployment rule the setup adds or has one it doesn't, or has no
#       secret RELEASE_APP_PRIVATE_KEY; and an App that is not installed
#       on the repository: an installation that covers all of the
#       organization's repositories is right, and one that covers only
#       selected repositories must list this one. It never reads app_key
#       or the key. Only an owner of the organization may list its Apps'
#       installations: for any other account, the audit says under "To
#       do" that the installation was not checked, and does not call it
#       drift.
#     - for a project whose file has pages: actions, a GitHub Pages site
#       that is missing, or that GitHub builds from a branch instead of a
#       GitHub Actions workflow, and an environment github-pages that is
#       missing, lets every ref use it, or lacks a deployment rule the
#       setup adds or has another. A project without pages is not checked,
#       and whatever site its repository has is no drift.
#     - for a project whose file has rubygems: true, an environment
#       rubygems that is missing, has a required reviewer or a wait timer,
#       lets every ref use it, or lacks a deployment rule the setup adds
#       or has another. A project without rubygems: true is not checked.
#     - for a project whose file has homebrew: true or scoop: true, an
#       organization that does not allow deploy keys. GitHub shows that
#       setting only to an owner of the organization, so for any other
#       account the audit says under "To do" that it was not checked,
#       and does not call it drift.
#     - a deploy key that may write, on every repository, except a key
#       titled "Cutter, for the releases of OWNER/REPO" on a tap
#       (homebrew-tap) or a bucket (scoop-bucket) of OWNER, when a
#       project file for OWNER/REPO says it publishes there. When the
#       audit was given no file for OWNER/REPO, it says under "To do"
#       that the key was not checked, and does not call it drift. It
#       never removes a key. GitHub shows the keys only to an admin of the
#       repository, so for any other account the audit says under "To
#       do" that they were not checked, and does not call it drift.
#     - a local folder that is a Git repository on a branch other than
#       trunk, with the command that renames it. The folder is the one
#       github.yml lists for the repository. A folder that does not exist
#       on this computer is no drift, and a repository with no folder in
#       github.yml is not checked: the audit says "not checked: no local
#       folder in github.yml" under it.
#
#     It changes no local folder, asks no forum, and refuses no account.
#     It reads one page of up to 100 direct collaborators. It runs every
#     command without a shell, and gives each 180 seconds: it kills one
#     that runs longer, stops, and exits with 1, saying which command and
#     how long.
#
#     Without PROJECT_FILE it checks every projects/*.yml.
#
# FILES
#     PROJECT_FILE    YAML, one per project (see projects/crosslint.yml).
#                     Its github part holds repository, visibility,
#                     description (optional), cutter_app (optional),
#                     pages (optional), rubygems (optional), homebrew
#                     (optional), and scoop (optional). A forum part, when
#                     present, holds slug.
#     github.yml      The site file (see github/github.example.yml): the
#                     collaborators; local_folders and local_root,
#                     which list the folders of this computer's clones;
#                     and app_id, which a project with cutter_app: true
#                     needs.
#
# OPTIONS
#     --config FILE     The site file (default: github.yml in the folder
#                       above this script's). A relative FILE is taken from
#                       the current folder, and one that starts with ~/
#                       from the home folder.
#     --gh COMMAND      The command to run instead of gh, with any leading
#                       arguments, split as a shell would split them, and
#                       run without one (default: gh). It must take gh's
#                       arguments.
#     -h, --help        Print this page
#
# EXIT STATUS
#     0    Nothing has drifted
#     1    Something has drifted, or a command failed or ran past its
#          time limit
#     2    Bad usage, or a bad site or project file, such as a site file
#          with no app_id for a project with cutter_app: true
#
# EXAMPLES
#     ruby github/audit/audit.rb
#     ruby github/audit/audit.rb projects/crosslint.yml
# ======================================================================

require_relative "../lib/repo_setup"

exit RepoSetup::AuditCli.new(
  ARGV,
  default_config: File.join(__dir__, "..", "github.yml"),
  default_projects: File.join(__dir__, "..", "..", "projects"),
  help: RepoSetup::ManPage.new(__FILE__).to_s
).run
