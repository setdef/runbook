# Setting up a project's category on a Discourse forum

Give a project a category on a Discourse forum, where people outside the project ask questions, report problems, and send patches by email. This runbook is for a Discourse admin. A category that people send email to needs settings beyond its name and colors, and it's easy to miss one: unless the category's `email_in_allow_strangers` is on, Discourse rejects mail from anyone with no forum account, and patches by email come from people who have never signed up. `forum/new_project_setup/new_project_setup.rb` sets the category up the same way every time, and [What the script does](#what-the-script-does) shows each of its API calls as a `curl` command, for doing it by hand or for seeing what the script changes.

The examples set up a project named Widget, with the slug `widget`, on the forum `forum.example.com`, and send its test patch from its clone in `~/code/setdef/widget`. Run every command from the root of this repository; the commands for the clone reach it with `git -C`.

## Before you start

- A Discourse forum that takes incoming email (see [How email reaches a category](#how-email-reaches-a-category)).
- An admin API key, made in Admin → Advanced → API keys, and the username of the user who made it.
- Ruby 3.2 or later. The script uses only Ruby's standard library, so there is nothing to install.
- The 1Password CLI, `op`, signed in, if the key is in 1Password.
- For each project: a name, a slug for its category, a background color, a text color, and an emoji. Use white text on a dark color, or black text on a light one.
- For the steps by hand: curl 7.55 or later, jq 1.6 or later, and zsh or bash.

## Set up the category

1. Copy `forum/forum.example.yml` to `forum/forum.yml`, the site file, and edit it. Git ignores `forum/forum.yml`, since its values differ from one forum to the next. It holds the forum's address, the user who made the key, where the script gets the key, and the pattern of a category's incoming address:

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

   Under `api_key`, give `op_reference` or `file`, not both:

   - `op_reference` is a 1Password secret reference, written `op://VAULT/ITEM/FIELD`. The script runs `op read` on it, without a shell, and takes the key from its standard output. `op` gets your terminal as its standard input, so it can ask you to sign in or unlock 1Password, and the script gives it 120 seconds, long enough to approve that prompt. When `op` runs longer, the script kills it and exits with status 2, saying that `op` did not finish within 120 seconds. The message never holds the key.
   - `file` is the path of a file that holds the key, such as `~/.config/forum/api-key`. Run `chmod 600` on the file, so that only you can read it. The script exits with status 2, and sends no request, when the file's group or other users can read it. On Windows, it reads the file and prints a warning on standard error instead; see [A key file on Windows](#a-key-file-on-windows).

   An environment variable is not a source. Every child process inherits the environment, and the system shows every process's arguments to other users, so the script takes the key from a file or from a command's standard output. It puts the key only in request headers, never prints it, and puts it in no process's arguments.

2. Write the project's files in `projects/`: `widget.yml`, and the two Markdown files it lists. The other runbooks' scripts read parts of `widget.yml` too ([Setting up a new project](../../new_project/README.md)), and this script reads its `forum` part:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   forum:
     name: Widget
     slug: widget
     color: "A2C93E"
     text_color: "000000"
     style: emoji
     emoji: link
     about: widget/about.md
     template: widget/template.md
   ```
   <!-- SPDX-SnippetEnd -->

   Quote both colors. YAML reads an unquoted color made of digits as a number, and the script refuses a color that isn't a string of six hexadecimal digits, with exit status 2 and a message that says which file and key to fix:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   text_color: 000000     # Wrong: YAML reads it as the number 0, and the script refuses it
   color: 001122          # Wrong: YAML reads it as the octal number 594, and the script refuses it
   text_color: "000000"   # Right
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run doesn't check the emoji's name. The forum lists the name of every emoji it has at `/emojis.json`, which needs no key, so this prints `true` for a name on that list, and `false` for one that isn't:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   curl -sS https://forum.example.com/emojis.json | jq --arg name link 'any(.[][]; .name == $name)'
   ```
   <!-- SPDX-SnippetEnd -->

   `about` and `template` are paths relative to the folder of the YAML file, so these two are `projects/widget/about.md` and `projects/widget/template.md`:

   - `about.md` is the category's description. Keep its first paragraph under 200 characters, since Discourse shows it where people choose a category. Then say what people do in the category, and how to send a patch by email.
   - `template.md` is the text a new topic starts with. It is starting text, not a form: a poster can delete any of it.

   `projects/crosslint.yml` and the files in `projects/crosslint/` are a complete set to copy from, and [The files](#the-files) lists every key.

3. Print the requests, and send none of them to the forum:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby forum/new_project_setup/new_project_setup.rb --dry-run projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   The dry run prints each request to the forum on standard output, with the key masked as `********`. It answers the lookups itself, as though the category exists, so it never prints the `POST` that creates one, and it shows `CATEGORY_ID`, `TOPIC_ID`, and `POST_ID` where the forum would give ids. On standard error it prints what it is about to do, ending with the request to GitHub when `widget.yml` has a `github` part:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   About to look for the category widget: GET /c/widget/show.json
   About to update the settings of category CATEGORY_ID: PUT /categories/CATEGORY_ID.json
   About to find the first post of topic TOPIC_ID: GET /t/TOPIC_ID.json
   About to read the text of post POST_ID: GET /posts/POST_ID.json
   About to replace the text of post POST_ID: PUT /posts/POST_ID.json
   About to ask GitHub whether the repository setdef/widget exists: GET https://api.github.com/repos/setdef/widget
   ```
   <!-- SPDX-SnippetEnd -->

   After the requests, it prints the report on standard output. A dry run reads none of the category's settings or text, so the report lists each one as a change:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Would change: set the topic template
   Would change: set the incoming address to replies+widget@forum.example.com
   Would change: turned on mail from addresses with no forum account
   Would change: replaced the text of the About post
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run still gets the key, so `op` must be signed in, and it still sends GitHub its request about the repository when `widget.yml` has a `github` part.

4. Run it:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby forum/new_project_setup/new_project_setup.rb projects/widget.yml
   ```
   <!-- SPDX-SnippetEnd -->

   Before each request, the script prints the same "About to" line as in the dry run on standard error, with the forum's ids, and with an extra `POST /categories.json` line when it creates the category. Each request, to the forum or to GitHub, has a time limit of 30 seconds.

   On standard output it prints the report: "Already" for each setting and text that is right, "Changed" for each change, "Nothing to change." when there is none, and "To do" for each thing it leaves to you. For a new category:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Changed: created the category widget
   Changed: set the topic template
   Changed: set the incoming address to replies+widget@forum.example.com
   Changed: turned on mail from addresses with no forum account
   Changed: replaced the text of the About post
   ```
   <!-- SPDX-SnippetEnd -->

   Run again on the same category, it sends nothing but the lookups, and prints:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Already: the topic template is right
   Already: the incoming address is replies+widget@forum.example.com
   Already: mail from addresses with no forum account is on
   Already: the About post is right
   Nothing to change.
   ```
   <!-- SPDX-SnippetEnd -->

   It exits with status 0 when the category is set up. When a request fails, it prints the HTTP status and the errors Discourse gave, and exits with 1. A bad site or project file, a missing Markdown file, or no key makes it exit with 2.

   When `widget.yml` has a `github` part and GitHub answers anything but 200 for its repository, the script prints a "To do" line on standard output, with the command that creates the repository. The command gives the script and the project file by absolute path, so you can run it from any folder. GitHub answers 404 for a private repository to a request with no key, so read the line as a clue. The script changes nothing because of it, and still exits with 0.

5. Send a test patch. From the project's clone, with [`git send-email`](https://git-send-email.io) set up, send one commit worth having to the category's address, such as one that links the category from the project's README, as [Afterward](#afterward) asks. Send a commit that you haven't pushed, on top of one that you have: in step 6 you move the branch back to `origin/trunk` and apply the patch there. In a new repository, the test patch is therefore the second commit, made after the first commit is pushed ([Setting up a new project](../../new_project/README.md)):

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   git -C ~/code/setdef/widget send-email --to=replies+widget@forum.example.com \
     --8bit-encoding=UTF-8 --suppress-cc=all -1
   ```
   <!-- SPDX-SnippetEnd -->

   `--8bit-encoding=UTF-8` declares the encoding of a patch with non-ASCII text, such as curly quotes in a license file or an accented author name. Without it, `git send-email` stops to ask for the encoding. `--suppress-cc=all` stops `git send-email` from copying the mail to the addresses in the patch, such as its author and the addresses in its trailers, so that the test patch goes to the category's address alone ([`git send-email`](https://git-scm.com/docs/git-send-email)).

   The topic appears once Discourse has the mail (with POP3, after its next poll), posted as the forum account whose address sent it. On a forum that runs the discourse-git-patches plugin, the post shows the commit message and the diff, with a link to download the patch. On a forum without it, the post shows only the commit message (see [What a patch looks like on the forum](#what-a-patch-looks-like-on-the-forum)).

6. Apply the patch, in the same clone. It still has the commit you sent as its branch tip, and `git am` can't apply it a second time, so first move the branch back to the remote's. `git reset --keep` keeps your uncommitted changes, and stops without changing anything if one of them would be overwritten ([`git reset`](https://git-scm.com/docs/git-reset)). The commit stays in the reflog. Then give the patch to `git am`, which keeps the commit's author.

   Apply it first from the public link. Open the topic in your browser, and look under its first post for "Download this patch", with the command that applies it. The [discourse-git-patches](https://github.com/setdef/discourse-git-patches) plugin, which posts a patch sent by email whole and offers it for download, adds the link. Its address ends in `/git-patches/POST_ID.patch`, and the number in that address is the `POST_ID` in the commands below. The link needs no API key and works for anyone who can see the post, so it comes first:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   git -C ~/code/setdef/widget reset --keep origin/trunk

   curl -sL https://forum.example.com/git-patches/POST_ID.patch | git -C ~/code/setdef/widget am
   ```
   <!-- SPDX-SnippetEnd -->

   `curl` fetches as a visitor who isn't signed in, so in a category that only some people can see it gets a 404.

   When the forum doesn't run the plugin, or `curl` gets a 404, fall back to the raw email of the topic's first post, which needs the admin API key. These commands use the `forum_curl` function from [What the script does](#what-the-script-does), so define it first:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   forum_curl https://forum.example.com/t/TOPIC_ID.json \
     | jq '.post_stream.posts[0].id'

   forum_curl https://forum.example.com/posts/POST_ID/raw-email.json \
     | jq -r .raw_email | git -C ~/code/setdef/widget am
   ```
   <!-- SPDX-SnippetEnd -->

   `TOPIC_ID` is the number at the end of the topic's address, and `POST_ID` is the number the first command prints. Check that the applied commit is the one you sent, with `git -C ~/code/setdef/widget show --stat`, then push it with `git -C ~/code/setdef/widget push`.

7. Optionally, check mail from someone with no forum account. Your forum account has the address you sent from in step 5, so Discourse took that patch whether or not `email_in_allow_strangers` is on, and patches from outside the project depend on that setting. Send the same commit again from an address that has no account on the forum, such as a second mailbox of yours, through an SMTP server that sends mail as that address (`git send-email`'s `--smtp-server` and `--smtp-user`, or your `sendemail` settings for it):

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   git -C ~/code/setdef/widget send-email --to=replies+widget@forum.example.com \
     --from=OTHER_ADDRESS --8bit-encoding=UTF-8 --suppress-cc=all -1
   ```
   <!-- SPDX-SnippetEnd -->

   `OTHER_ADDRESS` is that address. The topic appears posted as a staged user, the placeholder account Discourse makes for an address with no account. When no topic appears, check the category's `email_in_allow_strangers` and the site's `enable_staged_users` ([How email reaches a category](#how-email-reaches-a-category)), and the rejected mail in the forum's email logs, under Admin. There's nothing to apply from this topic: delete it once you have seen it.

To change the template or the description later, edit the project's Markdown files and run the script again. To change the incoming address, edit `address_pattern` and run it again. A second run creates no second category: it finds the one with the slug, reads its template, address, strangers setting, and description, and sends only what differs from the files.

## Afterward

- Link the category from the project: its README, its `--help`, and anywhere it tells people where to report a problem.
- Revoke the API key in Admin → Advanced → API keys, unless another setup follows soon.

## Reference

`ruby forum/new_project_setup/new_project_setup.rb --help` prints the script's manual, with every option and exit status. `--site FILE` reads another site file in place of `forum/forum.yml`. A relative path is taken from the current folder, and one that starts with `~/` from your home folder.

### The files

The site file, `forum/forum.yml`:

| Key | Required | What it holds |
| --- | --- | --- |
| `url` | yes | The forum's address, with no path. The script drops a trailing `/`. |
| `api_user` | yes | The username of the user who made the API key. |
| `api_key` | yes | A mapping with exactly one of `op_reference`, a secret reference that starts with `op://`, or `file`, a path, where `~` stands for your home folder. |
| `address_pattern` | yes | A category's incoming address, with `%{slug}` where the slug goes. |

The `forum` part of the project file:

| Key | Required | What it holds |
| --- | --- | --- |
| `name` | yes | The category's name. |
| `slug` | yes | The category's slug, which is part of its address on the forum and of its incoming address. |
| `color`, `text_color` | yes | Six hexadecimal digits each, with no `#`, in quotes. The script exits with status 2, and sends no request, for any other value, and for a number: YAML reads an unquoted `000000` as 0. |
| `style` | yes | Discourse's `style_type` for the category, such as `emoji`. |
| `emoji` | no | The emoji's name, such as `link`, for the `emoji` style. |
| `about` | yes | The path of the description's Markdown file, relative to the folder of the project file. |
| `template` | yes | The path of the template's Markdown file, relative to the folder of the project file. |

From the file's `github` part, when there is one, the script reads `repository` and ignores the rest.

### A key file on Windows

Ruby on Windows doesn't apply a file's mode, and reports the same mode for every file, so the script can't check who may read a key file. On Windows it reads the file whatever its mode, and prints a warning on standard error that says to keep it in a folder under your user folder, such as `C:\Users\you\.config\forum`. A file takes the permissions of its folder, and a folder under your user folder takes them from your user folder, which only you, the administrators, and the system can open by default. A folder elsewhere, such as one at the top of a drive, may be open to every account on the computer. Write the path in the site file with slashes, `C:/Users/you/.config/forum/api-key`, or with backslashes, without quotes or in single quotes. A key from 1Password has no file to protect, so the script prints no warning for `op_reference`.

### What the script does

Each step is one API call, shown here as `curl` and `jq`. Every call sends the same two headers, so these examples call a function, `forum_curl`, that adds them. Define it in your shell. It takes its two values from the site file, `forum/forum.yml`: replace `USER` with its `api_user`, the user who made the key, since a key works for one user only, and replace `op://VAULT/ITEM/FIELD` with its `op_reference`. Keep the single quotes, which a reference with spaces in it, such as `op://Private/forum.example.com API key/credential`, needs. Each definition is one line, so it pastes whole:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_key() { op read 'op://VAULT/ITEM/FIELD'; }
forum_curl() { curl -sS -H @<(printf 'Api-Key: %s\nApi-Username: USER\n' "$(forum_key)") "$@"; }
```
<!-- SPDX-SnippetEnd -->

To read the key from a file instead, give `forum_key` the site file's `file`: `forum_key() { cat ~/.config/forum/api-key; }`. Either way the shell holds the key in memory, never in an environment variable. `printf` is a shell builtin, so the key is in no process's arguments, and `-H @FILE` makes curl read the headers from a file, here a process substitution. The function reads the key again on each call.

#### 1. Find the category, and create it when it is missing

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

It prints `200` when a category has the slug, and `404` when none does. On `404`, create the category:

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
  | jq '.category | {id, slug, topic_url}'
```
<!-- SPDX-SnippetEnd -->

It prints the category's id. Discourse also makes an "About the Widget category" topic, whose first post is the category's description, and gives the topic's path as `topic_url`.

#### 2. Set the topic template and the incoming address

The script first compares the category's settings with the files. `GET /c/widget/show.json`, made with an admin key, answers with the category's `topic_template`, `email_in`, and `email_in_allow_strangers`. The script sends only the settings that differ. It compares the incoming address after trimming it and making it lower case, since Discourse saves it that way ([`Category#downcase_email`](https://github.com/discourse/discourse/blob/main/app/models/category.rb)). It compares the topic template as it is, except that a category with no template (`null`) and one with an empty template (`""`) are the same, since Discourse saves an empty one as it is. A project whose `template.md` is empty therefore gets "Already" for a category with no template.

To send them, build the request's body from the template file with `jq`, which escapes the text, then send it, with the category's id in place of `ID`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
jq -n --rawfile t projects/widget/template.md \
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

With `email_in_allow_strangers` on, Discourse takes mail for the category from addresses with no forum account (see [How email reaches a category](#how-email-reaches-a-category)).

CrossLint's template, `projects/crosslint/template.md`, has a heading for each thing a bug report needs:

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

#### 3. Replace the description

The description is the first post of the category's "About" topic. Its `topic_url`, from step 1, is a path such as `/t/about-the-widget-category/60`, and the number at the end is the topic's id, `TOPIC_ID` here. Find the topic's first post, and read its text from the `raw` field of `GET /posts/POST_ID.json`. The script replaces the text only when it differs from the file. It compares the two without trailing whitespace, since Discourse removes that from a post when it saves it ([`PostRevisor#cleanup_whitespaces`](https://github.com/discourse/discourse/blob/main/lib/post_revisor.rb)). To replace the text, with that post's id in place of `POST_ID`:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
forum_curl https://forum.example.com/t/TOPIC_ID.json \
  | jq '.post_stream.posts[0].id'

forum_curl https://forum.example.com/posts/POST_ID.json | jq -r .raw

jq -n --rawfile r projects/widget/about.md \
  '{post: {raw: $r, edit_reason: "Describe the Widget category"}}' > about.json

forum_curl -X PUT \
    -H 'Content-Type: application/json' \
    https://forum.example.com/posts/POST_ID.json \
    -d @about.json \
  | jq '.post | {id, topic_id}'
```
<!-- SPDX-SnippetEnd -->

#### 4. Ask GitHub about the repository

When the project file has a `github` part, the script asks GitHub's API about the repository in that part, with no key and no forum header. It first prints `About to ask GitHub whether the repository setdef/widget exists` and the request on standard error:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
curl -sS -o /dev/null -w '%{http_code}\n' https://api.github.com/repos/setdef/widget
```
<!-- SPDX-SnippetEnd -->

It prints a "To do" line for any answer but `200`, and sets nothing from the answer.

### What the script leaves alone

- Once the category exists, the script never changes its name, colors, style, or emoji. Change those in the category's settings on the forum.
- It changes none of the forum's site settings, such as `email_in` or `email_in_allowed_groups`.
- It doesn't use Discourse's form templates (the `enable_form_templates` site setting). They can require fields, but they replace the composer for every topic in the category, questions and patches included.

### How email reaches a category

Discourse polls one mailbox over POP3, or receives mail directly, and files each message by the address it was sent to. The Discourse documentation covers the setup: [Configuring Incoming Email to Create Category Topics or Group Messages](https://meta.discourse.org/t/configuring-incoming-email-to-create-category-topics-or-group-messages/380577) and [Set up reply by email with POP3 polling](https://meta.discourse.org/t/set-up-reply-by-email-with-pop3-support/14003).

Beyond that setup, the mail server has to accept `+suffix` sub-addressing on the forum's reply address, such as `replies@forum.example.com`, and deliver the mail for `replies+anything@forum.example.com` to the mailbox that Discourse polls. Discourse itself sends replies to `replies+KEY@forum.example.com`, where the key is 32 hexadecimal digits. A category's incoming address is `replies+SLUG@forum.example.com`, so a mail server that already delivers reply mail needs no change.

Discourse checks an incoming address for a group, then for a category, and only then tries it as a reply key (`Email::Receiver.check_address` in [`lib/email/receiver.rb`](https://github.com/discourse/discourse/blob/727f7566295ea82e955371ea1a45af9c77115df0/lib/email/receiver.rb)), so it never takes a slug for a key. It checks groups and categories only when the site setting `email_in` is on.

Discourse rejects mail from an address that has no forum account unless the category's `email_in_allow_strangers` is on. Patches by email come from people who have never signed up, so the script turns it on. Such a sender becomes a staged user, a placeholder account that Discourse creates when the site setting `enable_staged_users` is on (its default). Discourse takes mail from someone who does have an account only if they are in a group that the site setting `email_in_allowed_groups` lists. Its default is admins, moderators, and trust level 2. To take mail from every account, add the group Everyone to it.

To print the site's email settings, with the `forum_curl` function defined (this prints no key):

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

### What a patch looks like on the forum

Without the plugin described below, Discourse trims every incoming email (`EmailReplyTrimmer`, called from `lib/email/receiver.rb`), so the post shows only the commit message. The trimmer stops at the `---` line where the diffstat and the diff begin, and it drops the `From:` line with a commit's author when the sender isn't the author. Discourse keeps the whole email with the post, where staff can read it, and the forum returns it at `raw-email.json`, as in step 6 of [Set up the category](#set-up-the-category).

On a forum that runs the [discourse-git-patches](https://github.com/setdef/discourse-git-patches) plugin, the post shows the whole patch. The commit message is in a `text` code block, the author's name follows it, and everything after the `---` line, the diffstat and the diff, is in a `diff` code block. Under the post, the plugin adds a "Download this patch" link and the `git am` command that applies it. The plugin does this for an email with the form `git format-patch` writes: a diffstat after the `---` line and at least one `diff --git` line after that. A cover letter, a review, and any other email get Discourse's trimming as before.
