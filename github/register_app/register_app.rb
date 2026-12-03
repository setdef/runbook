#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# register_app - Register the GitHub App that Cutter uses, once per organization
# ======================================================================
#
# SYNOPSIS
#     ruby github/register_app/register_app.rb [OPTIONS]
#
# DESCRIPTION
#     Registers a GitHub App in the organization through GitHub's App
#     manifest flow, with you at your browser, and saves the App's private
#     key where the site file's app_key says. The App is private to the
#     organization, has write access to Contents and to Workflows, and has
#     no webhook.
#
#     app_key holds exactly one of:
#
#       op_reference: op://VAULT/ITEM/FIELD
#           A 1Password secret reference. The script creates the item ITEM
#           in the vault VAULT, a Secure Note with the key in a concealed
#           field labeled FIELD and the App's ID and page in the fields
#           "App ID" and "App page", so that op read op://VAULT/ITEM/FIELD
#           gives the key. Each name has only letters, digits, spaces, -,
#           _, and ., and doesn't start with -, which op reads as an
#           option.
#       file: PATH
#           A file that doesn't exist yet, in a folder that does. A
#           relative PATH is taken from the current folder, and one that
#           starts with ~/ from the home folder.
#
#     1. Checks the options, the site file, and where the key goes, so
#        that the script stops before it opens or registers anything. With
#        op_reference, it runs op vault get VAULT, which also checks that
#        op works and is signed in, and op item get ITEM --vault VAULT, and
#        stops when the vault is missing or the item exists: the script
#        never overwrites an item. It reads only whether each exists. With
#        file, PATH must not exist: the script never overwrites a file. A
#        real run then creates PATH, empty, so that the script stops now
#        when it can't write to the folder, and removes that empty file
#        when the run stops before the key is written.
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
#     4. With op_reference, runs op vault get VAULT again, so that
#        1Password approves op before the key exists, and asks you to sign
#        in or unlock it and press Enter while it fails, or end the input
#        to stop. A Ctrl-C at that prompt, or while op vault get runs, says that
#        GitHub created the App, which has no key, and how to generate
#        one, and ends the script as a Ctrl-C does. Then trades the code
#        for the App's ID and private key with
#        POST https://api.github.com/app-manifests/CODE/conversions, with
#        a time limit of 30 seconds each to connect, send, and read, and
#        no credential: the code is the credential.
#     5. Saves the private key. With op_reference, it checks with op item
#        get that the item is still missing, then runs
#        op item create --vault VAULT - and sends the item to op on
#        standard input, never in an argument. When that fails, it keeps
#        the key in memory, and asks you to press Enter to try again, or
#        end the input to give up; each later try runs op vault get first.
#        When you give up, it runs op item get once, since op may have
#        saved the item before it failed, and says to generate a new key
#        when the item isn't there, to check the item first when it is,
#        and both when op item get fails too.
#        When the item exists after a failed op item create, it creates no
#        second one and says to check it. A Ctrl-C while op vault get, op
#        item get, or op item create runs says that op may have saved the
#        item before it stopped, and to check it before generating a new
#        key, and ends the script as a Ctrl-C does. With file, it writes the
#        key to PATH, which step 1 created, readable by you alone except
#        on Windows.
#     6. Prints the report on standard output: the App's name, ID, slug,
#        and page, where the key is, and a "To do" line for installing the
#        App, with the address of the page where you pick its
#        repositories. It then offers to open that page.
#
#     Each op command runs as an argument list, with no shell and a time
#     limit of 120 seconds, and its standard output is thrown away. op vault
#     get writes to your terminal on standard error, so that a prompt to
#     sign in or unlock 1Password reaches you. The script reads what op item
#     get and op item create write there, and shows it only when it holds no
#     part of the key. The code, the private key, the client secret, and the
#     webhook secret never appear in what the script prints. Prompts, and
#     what it is about to run or send, go to standard error. Steps 2 to 4
#     have to finish within an hour, GitHub's limit for the manifest flow.
#
# OPTIONS
#     --org ORG          The organization (default: setdef)
#     --name NAME        The App's name, at most 34 characters (default:
#                        "Cutter for ORG"). You can change it again on
#                        GitHub before you create the App.
#     --config FILE      The site file (default: github.yml in the folder
#                        above this script's). A relative FILE is taken
#                        from the current folder, and one that starts with
#                        ~/ from the home folder.
#     --op COMMAND       The command to run instead of op, with any leading
#                        arguments, split as a shell would split them, and
#                        run without one (default: op). It must take op's
#                        arguments.
#     -n, --dry-run      Check the options, the site file, and where the
#                        key goes, running only the op commands that read,
#                        then print the manifest and each step. It sends
#                        nothing to GitHub, opens nothing, and writes
#                        nothing.
#     -h, --help         Print this page
#
# EXIT STATUS
#     0    The App is registered and its key saved (or, with --dry-run,
#          the steps are printed)
#     1    You stopped before the browser opened, ended the input before
#          you gave an address, or ended it while op vault get failed before
#          the exchange, GitHub refused the code or gave no answer,
#          or the key could not be saved and you gave up, or the item
#          exists after a failed op item create. When it stops after you pasted
#          an address, the message says GitHub may already have created the
#          App, which has no saved key, and gives the steps to generate a
#          new key, or says to check the item first when op may have
#          saved it.
#     2    Bad usage, checked before anything opens: a site file that is
#          missing, has no app_key, or has a bad one; an item that exists,
#          a vault that doesn't, or op that can't reach 1Password; a key
#          file that exists, whose folder doesn't, or that can't be
#          created; or an organization or App name GitHub would refuse
#     A Ctrl-C after you pasted an address ends the script as a Ctrl-C does,
#     once it has said what it leaves behind; it has no status of its own.
#
# EXAMPLES
#     ruby github/register_app/register_app.rb --dry-run
#     ruby github/register_app/register_app.rb
#     ruby github/register_app/register_app.rb --org widgets --config ~/widgets/github.yml
# ======================================================================

require_relative "../lib/repo_setup"

exit RepoSetup::RegisterAppCli.new(
  ARGV,
  default_config: File.join(__dir__, "..", "github.yml"),
  help: RepoSetup::ManPage.new(__FILE__).to_s
).run
