#!/usr/bin/env ruby
# frozen_string_literal: true

# ======================================================================
# new_project_setup - Set up a project's category on a Discourse forum
# ======================================================================
#
# SYNOPSIS
#     ruby forum/new_project_setup/new_project_setup.rb [OPTIONS] PROJECT_FILE
#
# DESCRIPTION
#     Brings the project's forum category to the state its files describe:
#
#     1. Looks for the category by its slug (GET /c/SLUG/show.json), and
#        creates it (POST /categories.json) only when none has the slug.
#     2. Compares the category's topic template, incoming email address,
#        and whether it takes mail from addresses with no forum account
#        (the category's answer to GET /c/SLUG/show.json) with what the
#        files give, and sends the ones that differ (PUT
#        /categories/ID.json). The address is the site file's
#        address_pattern, with %{slug} replaced by the slug. The script
#        compares the address without surrounding spaces and in lower
#        case, which is how Discourse saves it.
#     3. Compares the first post of the category's "About" topic (GET
#        /t/TOPIC_ID.json, then GET /posts/POST_ID.json) with the
#        project's description, without trailing whitespace, which
#        Discourse removes when it saves a post, and replaces the post
#        (PUT /posts/POST_ID.json) only when they differ.
#     4. When the project file has a github part, asks GitHub whether the
#        repository it names exists (GET https://api.github.com/repos/ORG/NAME,
#        with no key), and prints a "To do" line on standard output when
#        GitHub answers anything but 200. GitHub answers 404 for a private
#        repository to a request with no key. The answer changes nothing
#        and does not fail the script.
#
#     It prints a report on standard output: "Already:" for each setting
#     and text that is right, "Changed:" for each change, "Nothing to
#     change." when there is none, and "To do:" for each thing it leaves
#     to you. Running it again on a category it set up prints only
#     "Already:" lines and "Nothing to change.", and sends no request but
#     the lookups. It creates no second category.
#
#     Before each request to the forum or to GitHub, it says on standard
#     error what it is about to do, in a dry run too. Each request has a
#     time limit of 30 seconds.
#
#     Once the category exists, the script never changes its name,
#     colors, style, or emoji, and it changes none of the forum's site
#     settings.
#
#     For mail to reach the category, the mail server must accept +suffix
#     sub-addressing on the forum's reply address and deliver it to the
#     mailbox Discourse polls. See
#     https://meta.discourse.org/t/configuring-incoming-email-to-create-category-topics-or-group-messages/380577
#
# FILES
#     PROJECT_FILE    YAML, one per project, shared with the other runbooks
#                     (see projects/crosslint.yml). Its forum part holds
#                     name, slug, color, text_color, style, emoji (optional),
#                     about, and template. color and text_color are each
#                     six hexadecimal digits, with no #, in quotes: the
#                     script exits with 2 for any other value, a number
#                     included, since YAML reads an unquoted 000000 as 0.
#                     about and template are paths of
#                     Markdown files, relative to the folder of
#                     PROJECT_FILE: the category's description, and the
#                     text a new topic starts with. Its github part, when
#                     present, holds repository (ORG/NAME); the script
#                     ignores the rest of that part.
#     forum.yml       The site file (see forum/forum.example.yml): url,
#                     api_user, api_key (op_reference, or file: a path),
#                     and address_pattern.
#
#     The API key is an admin key, made in Admin > Advanced > API keys.
#     With op_reference, a 1Password secret reference written
#     op://VAULT/ITEM/FIELD, the script runs `op read` on it, without a
#     shell, and takes the key from its standard output. It gives op
#     your terminal as its standard input, so that op can ask you to sign
#     in or unlock 1Password, and 120 seconds to run: it kills an op that
#     runs longer and exits with 2, saying so, without the key. With file, it
#     reads the key from that file, which only its owner may be able to
#     read (chmod 600): it exits with 2 when the file's group or other
#     users can read it. On Windows, where Ruby doesn't apply a file's
#     mode, it reads the file and warns on standard error to keep it in
#     a folder under the user folder. An environment variable is not a
#     source, since every child process inherits the environment. The
#     key goes only in the Api-Key request header. The script never
#     prints it, and puts it in no process's arguments.
#
# OPTIONS
#     -n, --dry-run     Print each request to the forum, with the key
#                       masked, and send none of them. A dry run still
#                       gets the API key, and still asks GitHub about the
#                       repository. It answers the forum lookups itself, as
#                       though the category exists and has no settings and
#                       no text, so it never prints the POST, it shows
#                       CATEGORY_ID, TOPIC_ID, and POST_ID where the forum
#                       would give ids, and its report lists every setting
#                       and the About post as "Would change:".
#     --site FILE       The site file (default: forum.yml in the folder
#                       above this script's). A relative FILE is taken from
#                       the current folder, and one that starts with ~/
#                       from the home folder.
#     -h, --help        Print this page
#
# EXIT STATUS
#     0    The category is set up (or, with --dry-run, the requests are
#          printed)
#     1    A request failed, or the forum gave an answer the script can't
#          read. The script prints the HTTP status and the errors
#          Discourse gave, or says why no answer came
#     2    Bad usage, a bad site or project file, a missing Markdown
#          file, or no API key, including an op that ran past its time
#          limit
#
# EXAMPLES
#     ruby forum/new_project_setup/new_project_setup.rb --dry-run projects/crosslint.yml
#     ruby forum/new_project_setup/new_project_setup.rb projects/crosslint.yml
# ======================================================================

require_relative "../lib/forum_setup"

exit ForumSetup::Cli.new(
  ARGV,
  default_site: File.join(__dir__, "..", "forum.yml"),
  help: ForumSetup::ManPage.new(__FILE__).to_s
).run
