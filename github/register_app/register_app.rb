#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# register_app - Register the GitHub App that Cutter uses, once per organization
# ======================================================================
#
# SYNOPSIS
#     ruby github/register_app/register_app.rb [OPTIONS] --key-file FILE
#
# DESCRIPTION
#     Registers a GitHub App in the organization through GitHub's App
#     manifest flow, with you at your browser, and saves the App's private
#     key. The App is private to the organization, has write access to
#     Contents and to Workflows, and has no webhook.
#
#     1. Checks the options and the key file: FILE must not exist, and its
#        folder must. The script never overwrites a file. A real run then
#        creates FILE, empty, so that a folder it can't write to stops the
#        script before it opens or registers anything. It removes that
#        empty file when the run stops before the key is written.
#     2. Writes a page, in a new folder of the system's temporary folder,
#        whose form posts the App's manifest to
#        https://github.com/organizations/ORG/settings/apps/new with an
#        unguessable state. It prints the page's path, says "Press Enter
#        to open your browser", and opens the page when you press Enter.
#     3. You click "Register on GitHub" on the page, then "Create GitHub
#        App" on GitHub, and paste back the address your browser then
#        shows. The script checks that the address is on
#        https://github.com and carries this run's state, takes the code
#        from it, and asks again when it doesn't, or when you type a blank
#        line. It removes the page once it has the code, or when you stop.
#     4. Trades the code for the App's ID and private key with
#        POST https://api.github.com/app-manifests/CODE/conversions, with
#        a time limit of 30 seconds each to connect, send, and read, and
#        no credential: the code is the credential.
#     5. Writes the private key to FILE, which step 1 created, readable
#        by you alone except on Windows.
#     6. Prints the report on standard output: the App's name, ID, slug,
#        and page, and a "To do" line for installing it, with the address
#        of the page where you pick its repositories. It then offers to
#        open that page.
#
#     The code, the private key, the client secret, and the webhook
#     secret never appear in what the script prints. Prompts, and what it
#     is about to send, go to standard error. Steps 2 to 4 have to finish
#     within an hour, GitHub's limit for the manifest flow.
#
# OPTIONS
#     --org ORG          The organization (default: setdef)
#     --name NAME        The App's name, at most 34 characters (default:
#                        "Cutter for ORG"). You can change it again on
#                        GitHub before you create the App.
#     --key-file FILE    Where to save the private key. Required. A
#                        relative FILE is taken from the current folder,
#                        and one that starts with ~/ from the home folder.
#     -n, --dry-run      Check the options and the key file, print the
#                        manifest and each step, and contact no one, open
#                        nothing, and write nothing
#     -h, --help         Print this page
#
# EXIT STATUS
#     0    The App is registered and its key saved (or, with --dry-run,
#          the steps are printed)
#     1    You stopped before the browser opened, or ended the input before
#          you gave an address, GitHub refused the code or gave no answer,
#          or the key could not be written. When it stops after you pasted
#          an address, the message says GitHub may already have created the
#          App, which has no saved key, and gives the steps to generate a
#          new key.
#     2    Bad usage: no --key-file, a key file that exists, whose folder
#          doesn't, or that can't be created, or an organization or App
#          name GitHub would refuse
#
# EXAMPLES
#     ruby github/register_app/register_app.rb --dry-run --key-file ~/keys/cutter.pem
#     ruby github/register_app/register_app.rb --key-file ~/keys/cutter.pem
# ======================================================================

require_relative "../lib/repo_setup"

exit RepoSetup::RegisterAppCli.new(ARGV, help: RepoSetup::ManPage.new(__FILE__).to_s).run
