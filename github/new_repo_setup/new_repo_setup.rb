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
#     script takes every setting from what the file declares, never from
#     what exists now, so the order of the runbooks does not change the
#     result.
#
#     1. When the repository does not exist, stops with exit status 2 if
#        gh is signed in as an account that github.yml lists with a role
#        below admin. GitHub makes whoever creates a repository its admin,
#        so a person's account creates it. A dry run goes ahead, and says
#        under "To do" that a real run would stop there.
#     2. Creates the repository (gh repo create) when it does not exist,
#        with the visibility and description the file declares. An existing
#        repository keeps its visibility, and the report says so when it
#        differs from the file.
#     3. Turns off the wiki and Projects, turns on issues, and sets the
#        description when the file has one (PATCH /repos/ORG/NAME, only
#        for the settings that differ). When the file has a forum part,
#        which means the project takes patches and questions on the
#        forum, it also turns off pull requests. Without a forum part it
#        leaves pull requests as they are, and says so.
#     4. Limits who can open issues to collaborators, a setting with no
#        expiry, through GraphQL's updateRepository mutation, since the
#        REST API does not take it. In the same call it turns Discussions
#        off when the file has a forum part, and on when it has none.
#        That setting doesn't stop comments. So on a public repository
#        it also sets GitHub's interaction limit, which lets only
#        collaborators comment, open issues, and create pull requests,
#        for six months (GET, then PUT, on
#        /repos/ORG/NAME/interaction-limits), when there is none, when it
#        admits more than collaborators, or when it has less than 60
#        days left. When the organization's or the account's limit covers
#        the repository, GitHub refuses one on the repository, so the
#        script sends nothing, and when that limit admits more than
#        collaborators or has less than 60 days left, it says under "To
#        do" what to run. When the account isn't an admin of the
#        repository, it says under "To do" that the limit was not
#        checked. Run the audit at least once a month, so that the limit
#        never ends unnoticed.
#     5. Turns on private vulnerability reporting for a public repository
#        where it is off (GET, then PUT, on
#        /repos/ORG/NAME/private-vulnerability-reporting), so that a
#        person who finds a security problem has a private way to report
#        it. It leaves a private repository alone and says nothing. When
#        GitHub does not let the account read the setting, it says so
#        under "To do" and changes nothing.
#     6. Turns on immutable releases where they are off (GET, then PUT,
#        on /repos/ORG/NAME/immutable-releases), so that nobody can
#        change a published release's assets or move its tag. GitHub
#        answers "not found" to an account that is not an admin of the
#        repository whatever the setting is, so for such an account it
#        says under "To do" that the setting was not checked, and
#        changes nothing. Then it keeps two tag rulesets
#        (/repos/ORG/NAME/rulesets): "Release tags", under which no one
#        may update or delete a version tag (v and a digit, such as
#        v1.2.3), and "Release 1.0.0", under which
#        only the repository admin role may create, update, or delete
#        v1.0.0, with or without a package prefix such as ferro-url/.
#        It finds them by name: it creates one that is missing,
#        replaces one that differs, and leaves every other ruleset
#        alone, saying under "To do" when one with either name does not
#        target tags, and when another ruleset targets tags. When GitHub
#        does not let the account list the rulesets, it says under "To
#        do" that they were not checked, and changes nothing.
#     7. Checks that trunk is the default branch, and makes it the
#        default when the repository has a trunk branch and another
#        default. GitHub usually makes the first branch pushed to an
#        empty repository its default, so after the first push the run
#        often finds nothing to change. A new repository has no branch
#        until the first push, so the script says to push trunk and run
#        it again, and that the first branch pushed becomes the default.
#        When the local folder has no commit on trunk either,
#        it says to make the first commit before the push, and gives the
#        commands.
#     8. Sets the role of each collaborator that github.yml lists
#        (PUT /repos/ORG/NAME/collaborators/LOGIN), only where it
#        differs. It reports anyone else with a role under "To do", and
#        removes no one. GitHub gives a repository that a personal
#        account owns (its owner.type is User) two levels of access in
#        place of roles: the owner has admin, and every collaborator
#        push. There the script sends the PUT with no permission, which
#        GitHub takes only on an organization's repository, and reports
#        any other listed role under "To do" without sending anything.
#     9. When the file's github part has cutter_app: true, gives the
#        repository what setdef/Cutter's GitHub App needs: the repository
#        variable RELEASE_APP_ID, set to app_id from github.yml (GET, then
#        POST or PATCH, on /repos/ORG/NAME/actions/variables), only where
#        it differs; and the environment release, which will hold the
#        App's key, with no required reviewer and no wait timer, and
#        deployment rules that let only trunk, the release branches
#        (**/release/*), and the version tags (**/v[0-9]*, the pattern of
#        the ruleset "Release tags") use it (GET, then PUT, on
#        /repos/ORG/NAME/environments/release, and POST on its
#        deployment-branch-policies for each rule that is missing). It
#        removes no rule, and reports any other under "To do". Then, only
#        when the environment has no secret RELEASE_APP_PRIVATE_KEY (GET
#        /repos/ORG/NAME/environments/release/secrets/...), it reads the
#        App's private key from where app_key in github.yml says (op read
#        for op_reference, or the file), checks that it is a key in PEM
#        form on several lines, and stores it with gh secret set, sending
#        the key on standard input. It never replaces the secret, and
#        never prints the key; a dry run reads no key. Last, it checks
#        that the App is installed on the repository (GET
#        /orgs/ORG/installations). The usual installation covers all of
#        the organization's repositories, and then nothing is left to do
#        for this repository. Only when the installation covers selected
#        repositories does it list them (GET
#        /user/installations/ID/repositories), and when the repository is
#        not among them, says under "To do" where to add it by hand:
#        GitHub adds a repository to an installation only for a token
#        that a GitHub App issued or a fine-grained token, not for gh's
#        sign-in. When GitHub won't tell the account, it says under "To
#        do" that the installation was not checked. Without cutter_app it
#        does none of this, and reads neither app_id nor app_key.
#    10. When the file's github part has pages: actions, brings the
#        repository's GitHub Pages site to the state where a GitHub
#        Actions workflow builds it, which GitHub's REST API calls the
#        build type "workflow" (GET /repos/ORG/NAME/pages, then POST with
#        build_type=workflow when the repository has no site, or PUT with
#        build_type=workflow when GitHub builds the site from a branch).
#        It leaves a site that a workflow builds alone, and changes
#        nothing else about a site: not its custom domain, not HTTPS, and
#        not the workflow. Then it sets up the environment github-pages,
#        which that workflow deploys from: it creates it when it is
#        missing, and lets only the refs that match its deployment rules
#        use it (GET, then PUT, on
#        /repos/ORG/NAME/environments/github-pages), adding a rule for
#        trunk and one for the version tags (**/v[0-9]*) where missing
#        (POST on its deployment-branch-policies). It removes no rule,
#        and reports any other under "To do". When a call fails, it
#        prints the place in Settings to do it by hand. Without pages it
#        does none of this, and leaves the site and the environment as
#        they are.
#    11. When the file's github part has rubygems: true, creates the
#        environment rubygems, or sets up the one that exists, for the job
#        that publishes the project's gems with Cutter to use, with
#        no required reviewer and no wait timer, and deployment rules that
#        let only trunk, the release branches (**/release/*), and the
#        version tags (**/v[0-9]*) use it (GET, then PUT, on
#        /repos/ORG/NAME/environments/rubygems, and POST on its
#        deployment-branch-policies for each rule that is missing). It
#        never removes a rule, and reports under "To do" a rule it doesn't
#        add. When a call fails, it prints the place in Settings to do it
#        by hand. Without rubygems: true it does none of this.
#    12. When the file's github part has homebrew: true or scoop: true,
#        which declares that the project publishes that way with
#        setdef/Cutter, to the repository homebrew-tap or scoop-bucket
#        of the repository's owner, and an organization owns the
#        repository, allows deploy keys in the organization when they
#        aren't allowed (GET /orgs/ORG, then PATCH with
#        deploy_keys_enabled_for_repositories=true). Before the PATCH, it
#        says on standard error what that lets people do: whoever
#        administers a repository of the organization can add a deploy
#        key to that repository, and such a key doesn't end. GitHub
#        shows the setting only to an owner of the organization, so the
#        script trusts a "no" only when GET /user/memberships/orgs/ORG
#        says the account is one. Otherwise it says under "To do" that
#        the setting was not checked, with the command an owner runs.
#        When the PATCH fails, it prints the place in Settings to do it
#        by hand. It also says under "To do" when homebrew-tap or
#        scoop-bucket doesn't exist (GET /repos/OWNER/NAME), since it
#        has to exist before cutter connect runs, which would otherwise
#        make one without the shared settings. It doesn't make a deploy key or store a secret;
#        cutter connect does both. Last, it lists the repository's deploy
#        keys (GET /repos/ORG/NAME/keys) and says under "To do" which
#        may write, except a key that cutter connect made on this
#        repository, when it is a tap or bucket, for a project the run
#        was given a file for. It removes none. GitHub shows the keys
#        only to an admin, and for any other account it says that they
#        were not checked. Without homebrew or scoop it does none of
#        this.
#    13. When the file has a forum part and github.yml has a forum_url,
#        asks the forum for the category (GET /c/SLUG/show.json), and
#        reports under "To do" when the forum answers anything but 200
#        or gives no answer. The script sets nothing from the answer,
#        and the check fails nothing.
#    14. Runs git init -b trunk in the local folder when the folder is
#        not a Git repository, then adds origin, the repository's SSH
#        address (git@github.com:ORG/NAME.git). An origin that names the
#        same repository in any form (https://github.com/ORG/NAME,
#        git@github.com:ORG/NAME, or ssh://git@github.com/ORG/NAME, with
#        or without .git, in any letter case) is right, and is left
#        alone. An origin that points elsewhere is left alone too, and
#        the script exits with 1. In a Git repository on a branch other
#        than trunk, it prints a "To do" line with the command that puts
#        the folder on trunk: git -C PATH switch trunk when the folder
#        has a local trunk, git -C PATH switch --track origin/trunk when
#        it has only origin/trunk, and git -C PATH branch -m OLD trunk
#        when it has neither. It runs none of them. It changes nothing else in an existing folder, whatever
#        its history.
#
#     It can run again at any time: it creates only what is missing, and
#     sends only the settings and roles that differ. It prints a report
#     on standard output: "Already:" for each setting that is right,
#     "Changed:" for each change, "Nothing to change." when there is
#     none, and "To do:" for each thing it leaves to you. A "To do:" line
#     that says to run the script again gives the command with the
#     --config, --path, and --gh you gave, each path made absolute.
#     Before each command that changes something, it says on standard
#     error what it is about to run, and before it asks the forum about
#     the category, in a dry run too, what it is about to ask. It runs
#     every command without a shell, and gives each 180 seconds: it kills
#     one that runs longer, stops, and exits with 1, saying which command
#     and how long. The curl that asks the forum also gets --max-time 30,
#     and when it fails or runs out of time, the report says so under
#     "To do".
#
# FILES
#     PROJECT_FILE    YAML, one per project, shared with the other runbooks
#                     (see projects/crosslint.yml). Its github part holds
#                     repository (ORG/NAME), visibility (public or
#                     private), description (optional), cutter_app
#                     (optional, true or false), pages (optional,
#                     actions, when a GitHub Actions workflow builds the
#                     project's GitHub Pages site), and rubygems (optional,
#                     true or false, true when the project publishes gems
#                     with Cutter), homebrew, and scoop (each optional, true
#                     or false, true when the project publishes that way with
#                     Cutter). Its forum
#                     part, when present, holds slug, the forum category's
#                     slug; the script ignores the other forum keys.
#     github.yml      The site file (see github/github.example.yml). It
#                     holds collaborators, a mapping of account name to
#                     role (pull, triage, push, maintain, or admin);
#                     forum_url (optional); local_folders, a mapping of
#                     repository (ORG/NAME) to the folder of its clone;
#                     and local_root (optional), a folder that holds
#                     ORG/NAME for each repository local_folders leaves
#                     out; and app_id, the ID of Cutter's GitHub App, and
#                     app_key, where its private key is, which a project
#                     with cutter_app: true needs. A folder starts with /
#                     or ~/. On Windows, it
#                     may also start with a drive letter, a colon, and /
#                     or \, such as C:/Users/you/code.
#
# OPTIONS
#     --config FILE     The site file (default: github.yml in the folder
#                       above this script's)
#     --path DIR        The local folder (default: the folder github.yml
#                       lists for the repository)
#                       A relative FILE or DIR is taken from the current
#                       folder, and one that starts with ~/ from the home
#                       folder.
#     --gh COMMAND      The command to run instead of gh, with any leading
#                       arguments, split as a shell would split them, and
#                       run without one (default: gh). It must take gh's
#                       arguments.
#     -n, --dry-run     Run the commands that only read, print each command
#                       that would change something, and change nothing
#     -h, --help        Print this page
#
# EXIT STATUS
#     0    The repository is set up (or, with --dry-run, would be)
#     1    A command failed or ran past its time limit, or origin points
#          at another repository
#     2    Bad usage, no local folder (no --path, and none in github.yml),
#          a bad site or project file (app_id or app_key missing for a
#          project with cutter_app: true among them), or, when the
#          repository does not
#          exist, gh is signed in as an account that github.yml lists with
#          a role below admin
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
