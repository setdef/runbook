# Setting up a project's category on a Discourse forum

Give each project a category on a Discourse forum, where people outside the project ask questions, report problems, and send patches by email. This runbook is for a Discourse admin. Run `forum/new_project_setup/new_project_setup.rb` to do it, or follow the API calls under "What the script does" to do it by hand or to see what the script changes.

The examples use a project named Widget, with the slug `widget`, on the forum `forum.example.com`.

## Before you start

- A Discourse forum where incoming email works (see "How email reaches a category").
- An admin API key, made in Admin → Advanced → API keys, and the name of the user who made it.
- Ruby 3.2 or later for the script. It uses only the standard library, so there is nothing to install. For the by-hand steps, `curl` and `jq`.
- For each project: a name, a slug for its category, a color, a text color, and an emoji. Use white text on a dark color or black text on a light one.

## Run the script

1. Copy `forum/forum.example.yml` to `forum/forum.yml` (Git ignores it) and edit it. It holds the forum's URL, the user who made the key, where the script gets the key, and the pattern of a category's incoming address:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   url: https://forum.example.com
   api_user: admin
   api_key:
     op_reference: op://VAULT/ITEM/FIELD
   address_pattern: replies+%{slug}@forum.example.com
   ```
   <!-- SPDX-SnippetEnd -->

   Under `api_key`, give `op_reference` or `file`, and not both:

   - `op_reference` is a 1Password secret reference written `op://VAULT/ITEM/FIELD`. The script runs `op read` on it, without a shell, and takes the key from its standard output.
   - `file` is the path of a file that holds the key, such as `~/.config/forum/api-key`. Only the file's owner may be able to read it: run `chmod 600` on it. The script exits with 2, before it sends any request, when the file's mode lets its group or others read it.

   An environment variable is not a source. Every child process inherits the environment, and the system shows every process's arguments to other users, so the script takes the key from a file or from a command's standard output. The key goes only in request headers. The script never prints it and puts it in no process's arguments.

2. Write the project's files in `projects/`. The YAML file describes the project, and other runbooks read parts of it too. This runbook reads the `forum` part, and its `about` and `template` entries give the paths of two Markdown files, relative to the folder of the YAML file. `projects/crosslint.yml` is an example:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   forum:
     name: CrossLint
     slug: crosslint
     color: A2C93E
     text_color: "000000"
     style: emoji
     emoji: link
     about: crosslint/about.md
     template: crosslint/template.md
   ```
   <!-- SPDX-SnippetEnd -->

   The file's `github` part, which the repository runbook reads, can name the project's repository (`repository: setdef/CrossLint`). This script asks GitHub whether that repository exists, and prints a "To do" line when GitHub answers anything but 200. A private repository answers 404 to everyone, so read the line as a clue. The answer changes nothing and does not fail the script.

   `about.md` is the category's description. Keep its first paragraph under 200 characters, since Discourse shows it where people choose a category. Then say what people do in the category and how to send a patch by email. `template.md` is the text a new topic starts with. It is starting text, not a form: a poster can delete any of it. Discourse's form templates (the `enable_form_templates` setting) can require fields, but they replace the composer for every topic in the category, questions and patches included, so this setup doesn't use them.

3. Print the requests with the key masked, and send nothing:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby forum/new_project_setup/new_project_setup.rb --dry-run projects/crosslint.yml
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run answers the lookups itself, as though the category exists, so it never prints the `POST`, and it shows `CATEGORY_ID`, `TOPIC_ID`, and `POST_ID` where the forum would give ids.

4. Run it:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby forum/new_project_setup/new_project_setup.rb projects/crosslint.yml
   ```
   <!-- SPDX-SnippetEnd -->

   The script says on standard error what it is about to do before each request. Each request has a time limit of 30 seconds. Running it again gives the same result: it creates the category only when none has the slug, so edit the project's files and run it again to change the template, the description, or the incoming address.

`ruby forum/new_project_setup/new_project_setup.rb --help` prints the script's manual. It exits with 0 on success, 1 when a request fails (it prints the HTTP status and the `errors` Discourse gave), and 2 for bad usage or a bad config file. The script does not set the category's color, name, or emoji after creating it, and it changes none of the forum's site settings. Change those in the admin interface.

## How email reaches a category

Discourse polls one mailbox over POP3, or receives mail directly, and files each message by the address it was sent to. The Discourse documentation covers the setup: [Configuring Incoming Email to Create Category Topics or Group Messages](https://meta.discourse.org/t/configuring-incoming-email-to-create-category-topics-or-group-messages/380577) and [Set up reply by email with POP3 polling](https://meta.discourse.org/t/set-up-reply-by-email-with-pop3-support/14003).

The mail server needs one thing beyond that: the forum's reply address, such as `replies@forum.example.com`, must accept `+suffix` sub-addressing, and the mail for `replies+anything@forum.example.com` must reach the mailbox that Discourse polls. Discourse itself sends replies to `replies+KEY@forum.example.com`, where the key is 32 hexadecimal digits. A category's incoming address is `replies+SLUG@forum.example.com`, which needs no change to the mail server.

Discourse checks an incoming address for a group, then a category, and only then tries it as a reply key (`Email::Receiver.check_address` in [`lib/email/receiver.rb`](https://github.com/discourse/discourse/blob/727f7566295ea82e955371ea1a45af9c77115df0/lib/email/receiver.rb)), so a slug never reads as a key. It checks groups and categories only when the site setting `email_in` is on.

Discourse rejects mail from an address that has no forum account unless the category's `email_in_allow_strangers` is on. Patches by email come from people who have never signed up, so the script turns it on. Such a sender becomes a staged user, a placeholder account that Discourse creates when the site setting `enable_staged_users` is on (its default). Mail from someone who does have an account is taken only if they are in a group that the site setting `email_in_allowed_groups` lists. Its default is admins, moderators, and trust level 2. To take mail from every account, add the group Everyone to it.

To check the site's email settings (this prints no key):

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl https://forum.example.com/admin/site_settings.json \
| jq -r '.site_settings[]
    | select(.setting | test("^(reply_by_email_enabled|reply_by_email_address|email_in|email_in_allowed_groups|enable_staged_users|pop3_polling_enabled|pop3_polling_host|pop3_polling_username)$"))
    | "\(.setting)=\(.value)"'
```
<!-- SPDX-SnippetEnd -->

`forum_curl` is the function that "What the script does" defines. Define it before you run this command.

## What the script does

Each step below is one API call, as a script of `curl` and `jq`. They send the same two headers, so these examples call a function, `forum_curl`, that adds them. Define it in your shell with the key's source, and replace `admin` with the user who made the key:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl() {
  curl -sS -H @<(printf 'Api-Key: %s\nApi-Username: %s\n' "$(op read op://VAULT/ITEM/FIELD)" admin) "$@"
}
```
<!-- SPDX-SnippetEnd -->

To read the key from a file instead, replace `op read op://VAULT/ITEM/FIELD` with `cat ~/.config/forum/api-key`. Both read the key into the shell's memory, never into an environment variable. `printf` is a shell builtin, so the key is in no process's argument list, and `-H @FILE` makes curl read the headers from a file, here a process substitution. Use curl 7.55 or later, and zsh or bash, which have process substitution. The function runs the substitution again on each call, so it reads the key again each time. The script builds each JSON body with Ruby's `JSON`, and these examples use `jq`, which escapes the text of a file the same way.

### 1. Find the category, and create it when it is missing

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl -o /dev/null -w '%{http_code}\n' \
  https://forum.example.com/c/widget/show.json
```
<!-- SPDX-SnippetEnd -->

It prints `200` when a category has the slug and `404` when none does. On `404`, create the category:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl -X POST \
    -H 'Content-Type: application/json' \
    https://forum.example.com/categories.json \
    -d '{"name":"Widget","slug":"widget","color":"A2C93E","text_color":"000000","style_type":"emoji","emoji":"link"}' \
  | jq '.category | {id, slug}'
```
<!-- SPDX-SnippetEnd -->

It prints the category's id. Discourse also makes an "About the Widget category" topic, whose first post becomes the category's description in step 3.

### 2. Set the topic template and the incoming address

Build the request from the template file with `jq`, which escapes the text, then send it with the category's id (`ID` here):

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
jq -n --rawfile t template.md \
  '{topic_template: $t,
    email_in: "replies+widget@forum.example.com",
    email_in_allow_strangers: true}' > category.json

forum_curl -X PUT \
    -H 'Content-Type: application/json' \
    https://forum.example.com/categories/ID.json \
    -d @category.json \
  | jq '.category | {id, email_in, email_in_allow_strangers, topic_template}'
```
<!-- SPDX-SnippetEnd -->

CrossLint's template asks for what a bug report needs:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```markdown
**What I ran** (the command, and the folder I ran it in):

**What happened** (the output, in a code block):

**What I expected:**

**`crosslint --version`, and the system** (such as macOS 26 on Apple silicon):
```
<!-- SPDX-SnippetEnd -->

### 3. Replace the description

The description is the first post of the category's "About" topic. The category from step 1 has a `topic_url` such as `/t/about-the-widget-category/60`, and the topic's id (`TOPIC_ID` here) is the number at the end. Find that topic's first post, then replace its text:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl https://forum.example.com/t/TOPIC_ID.json \
  | jq '.post_stream.posts[0].id'

jq -n --rawfile r about.md \
  '{post: {raw: $r, edit_reason: "Describe the Widget category"}}' > about.json

forum_curl -X PUT \
    -H 'Content-Type: application/json' \
    https://forum.example.com/posts/POST_ID.json \
    -d @about.json \
  | jq '.post | {id, topic_id}'
```
<!-- SPDX-SnippetEnd -->

## Send a test patch

From a clone of the project, send one commit worth having to the category's address:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
git send-email --to=replies+widget@forum.example.com -1
```
<!-- SPDX-SnippetEnd -->

The topic appears after Discourse's next POP3 poll, posted as the forum account whose address sent it.

Discourse trims every incoming email (`EmailReplyTrimmer`, called from `lib/email/receiver.rb`), so the post shows only the commit message: the trimmer stops at the `---` line where the diffstat and the diff begin, and it drops the `From:` line that gives a commit's author when the sender isn't the author. The whole email is kept with the post, and staff can read it. To apply a patch, fetch the raw email of the topic's first post and give it to `git am`, which keeps the commit's author:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl https://forum.example.com/t/TOPIC_ID.json \
  | jq '.post_stream.posts[0].id'

forum_curl https://forum.example.com/posts/POST_ID/raw-email.json \
  | jq -r .raw_email > patch.eml

git am patch.eml
```
<!-- SPDX-SnippetEnd -->

Then push it.

## Afterward

- Link the category from the project: its README, its `--help`, and anywhere it tells people where to report a problem.
- Revoke the API key in Admin → Advanced → API keys when the setup is done, unless another setup follows soon.
