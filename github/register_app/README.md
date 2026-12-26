# Registering the GitHub App for CI

setdef/Cutter acts on a project's repository as a GitHub App, with write access to the repository's contents and its workflow files, so the organization needs that App registered once. `github/register_app/register_app.rb` registers it through GitHub's App manifest flow ([Registering a GitHub App from a manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest)): the script prepares the App's settings, you create the App in your browser, and the script saves the App's private key in 1Password, or in a file, where the site file says. GitHub keeps no copy of the private key, so the place the script saves it holds the only one. You do this once for each organization. [What the script does](#what-the-script-does) shows each step, for seeing what it runs and sends, and where.

The examples register the App in `setdef` and save its key in 1Password as `op://Private/Cutter for setdef/private key`: the item `Cutter for setdef` in the vault `Private`, with the key in its field `private key`. Run every command from the root of this repository.

## Before you start

- An account that owns the organization. GitHub lets you register an App under an organization you own, or one that has made you a GitHub App manager for all its Apps ([Registering a GitHub App](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app)), but the manager role doesn't let you install Apps on the organization ([Adding and removing GitHub App managers in your organization](https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/adding-and-removing-github-app-managers-in-your-organization)), and in the last step you install it.
- A browser signed in to GitHub with that account, on the computer where you run the script.
- Ruby 3.2 or later. The script uses only Ruby's standard library, so there is nothing to install.
- The 1Password CLI, `op`, signed in, with a vault where you may create items ([Get started with 1Password CLI](https://www.1password.dev/cli/get-started)). To save the key in a file instead, you need no `op`.
- An hour. GitHub's manifest flow has to finish within one hour ([Registering a GitHub App from a manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest)).

## Register the App

1. Say where the key goes. In the site file, `github/github.yml`, add `app_key` with a 1Password secret reference. Copy `github/github.example.yml` to `github/github.yml` first if you have no site file yet; Git ignores `github/github.yml`. The other GitHub scripts read the same file. The new-repository script reads `app_key` only for a project file with `cutter_app: true`, to store the key in that repository ([step 9](../new_repo_setup/README.md#9-give-the-repository-what-cutters-github-app-needs)), and the audit never reads it, so a mistake in it stops neither of them for any other project:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   app_key:
     op_reference: op://Private/Cutter for setdef/private key
   ```
   <!-- SPDX-SnippetEnd -->

   The reference is written `op://VAULT/ITEM/FIELD`. The vault must exist, and the vault must have no item named ITEM yet: the script creates the item, and never overwrites one, because the item in the way may hold another App's only copy of its key. Write each name with letters, digits, spaces, `-`, `_`, and `.` only, the characters 1Password accepts in a name in a secret reference ([Secret reference syntax](https://www.1password.dev/cli/secret-reference-syntax)), and start none with `-`: `op` reads an argument that starts with `-` as an option, and `-` alone as its standard input. The script puts the App's ID and page in two more fields, `App ID` and `App page`, and 1Password gives an item its notes in a field labeled `notesPlain`, so FIELD can be none of these.

   To save the key in a file instead, give `file` in place of `op_reference`, never both. Make a folder for it first, under your home folder and outside every repository and every folder a cloud service copies:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   mkdir -m 700 ~/keys
   ```
   <!-- SPDX-SnippetEnd -->

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```yaml
   app_key:
     file: ~/keys/cutter-for-setdef.pem
   ```
   <!-- SPDX-SnippetEnd -->

   The script writes the key only to a file that doesn't exist yet, in a folder that does, and never overwrites a file. An environment variable is not a place for the key: every child process inherits the environment.

2. Run the script with `--dry-run` to see the App's settings and each step:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/register_app/register_app.rb --dry-run
   ```
   <!-- SPDX-SnippetEnd -->

   A dry run checks the site file and `app_key` as a real run does, so it runs the two `op` commands that only read, and says so on standard error:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   About to check that 1Password has the vault Private: op vault get Private
   About to check that the vault Private has no item named Cutter for setdef: op item get Cutter\ for\ setdef --vault Private
   ```
   <!-- SPDX-SnippetEnd -->

   So `op` must be signed in for a dry run too. The dry run then prints the manifest it would send, and:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Would run: open PAGE
   Would run: op vault get Private
   Would run: POST https://api.github.com/app-manifests/CODE/conversions
   Would run: op item create --vault Private -
   Would run: open https://github.com/apps/SLUG/installations/new
   Would change: registered the GitHub App Cutter for setdef in setdef
   Would change: saved its private key in 1Password as op://Private/Cutter for setdef/private key
   To do: install the App on the repositories that use it, and on no others: https://github.com/apps/SLUG/installations/new
   To do: keep the item Cutter for setdef in the 1Password vault Private until each repository that uses the App has the key: GitHub keeps no copy of the private key
   ```
   <!-- SPDX-SnippetEnd -->

   It sends nothing to GitHub, opens nothing, and creates nothing. With `file`, it runs and lists no `op` command, and its report says `wrote its private key to` the file's path. `open` is the command that opens a page in your browser on macOS. On Windows the script runs `explorer.exe`, and elsewhere `xdg-open`.

3. Run it for real:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/register_app/register_app.rb
   ```
   <!-- SPDX-SnippetEnd -->

   The script checks 1Password again, or, with `file`, creates the empty key file, so that it stops now, before anything is registered, when the vault doesn't exist, an item is in the way, or it can't write to the key file's folder. It then prints the path of a page it wrote on your computer, and says "Press Enter to open your browser." Press Enter. If your browser doesn't open the page, open the path it printed.

4. On the page, click **Register on GitHub**. GitHub shows the App's name, which you can still change. Click **Create GitHub App**.

5. Copy the address from your browser's address bar, and paste it at the script's prompt. The script checks that the address is on `https://github.com` and comes from this run, and asks again when it doesn't, or when you press Enter with nothing typed. To stop instead, end the input (Ctrl-D, or Ctrl-Z then Enter on Windows). With `op_reference`, the script then runs `op vault get` again, so that 1Password approves `op` before the key exists. Then it asks GitHub for the App's ID and private key, saves the key, and prints a report with the App's ID, slug, and page.

   1Password's approval of `op` expires after 10 minutes without an `op` command, and when 1Password locks ([1Password app integration security](https://www.1password.dev/cli/app-integration-security)), and you may spend that long in your browser. So 1Password may ask you to approve `op` again after you paste the address: approve it. When `op vault get` fails there, `op` says why on your terminal, and the script says "Press Enter to try again, or end the input to stop." Sign in to 1Password or unlock it, and press Enter. The script hasn't asked GitHub for the key yet, and the code in the address stays good until GitHub's hour ends. If you end the input instead, the script stops with exit status 1, and the App that GitHub created has no key until you generate one, as [Afterward](#afterward) says. Ctrl-C at that prompt, or while `op vault get` runs, stops the script too, once it has said that GitHub created the App and given the steps to generate a key.

   If `op item create` fails after GitHub has sent the key, the script keeps the key in memory, gives `op`'s message, and says "Press Enter to try again, or end the input to give up." Fix what `op` says, such as by signing in to 1Password, and press Enter. Ending the input, or pressing Ctrl-C at the prompt, loses the key: the script writes it nowhere else. Since `op` may have saved the item before it failed, the script first runs `op item get` once. When the item isn't there, the script names the App and gives the steps to generate a new key, as [Afterward](#afterward) does. When it is there, the script says so, names the App, and says to check the item with the line-count check under [Register the App](#register-the-app) before you generate a new key. When `op item get` fails too, the script says it couldn't tell, and gives both instructions: check the item with the line-count check, and generate a new key if there is no item or the check prints `1` or fails. Ctrl-C while `op vault get`, `op item get`, or `op item create` runs stops the script too, once it has named the App, said that `op` may have saved the item before it stopped, and said to check the item with the line-count check before you generate a new key. When the item exists after a failed `op item create`, `op` may have saved it after all, so the script creates no second item, stops with exit status 1, and says to check the item with the line-count check.

6. The script says "Press Enter to open the installation page, where you pick the repositories." Press Enter, choose **Only select repositories**, pick the repositories that use Cutter, and click **Install** ([Installing your own GitHub App](https://docs.github.com/en/apps/using-github-apps/installing-your-own-github-app)). [Why only the repositories that use it](#why-only-the-repositories-that-use-it) says why. To leave it for later, end the input instead (Ctrl-D, or Ctrl-Z then Enter on Windows): the report holds the page's address.

7. Run the line-count check, which checks that 1Password gives the key back whole. It prints the number of lines in the key, never the key:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   op read 'op://Private/Cutter for setdef/private key' | wc -l
   ```
   <!-- SPDX-SnippetEnd -->

   A private key in PEM form has a line for its start, a line for its end, and lines of base64 between them, so the number is well over 1. A `1` means the key came back on one line; generate a new key, as [Afterward](#afterward) says, and keep it in a file until you have a way to keep its lines in 1Password. Keep the single quotes, which a reference with spaces in it needs.

The script exits with status 0 when the App is registered and its key saved. It exits with 1 when you stop before the browser opens, end the input before you give an address, or end it while 1Password doesn't answer before the script asks GitHub for the key, when GitHub refuses the code or gives no answer, when the key can't be saved and you end the input, or when the item exists after a failed `op item create`. When it stops after you paste an address, the script says that GitHub may already have created the App, gives the App's name, and gives the steps to generate a new key, or, when `op` may have saved the item, says to check the item first. It never prints the key, and when it can't save the key in 1Password, it writes it nowhere else. It exits with 2, before it opens anything, for bad usage: a site file that is missing, has no `app_key`, or has a bad one; an `op` that is missing, signed out, or locked; a vault that doesn't exist, or an item that does; a key file that exists, that is in a folder that doesn't, or that the script can't create; or an organization or App name that GitHub would refuse. Ctrl-C after you paste an address ends the script as Ctrl-C does, with no status of its own, once the script has said what it leaves behind. A run that is killed, with `kill -9` for example, can't remove the empty key file it made, so the next run exits with 2 and says the file may be left over from it: delete the file if it holds nothing.

## Afterward

Keep the item, or the key file, until each repository that uses the App has the key. Keep a key file out of every repository and every cloud folder. GitHub stores only the public part of the key ([Managing private keys for GitHub Apps](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/managing-private-keys-for-github-apps)), so the place the script saved it holds the only copy. The new-repository script gives the key to each repository whose project file says `cutter_app: true`, from the place `app_key` names ([step 9](../new_repo_setup/README.md#9-give-the-repository-what-cutters-github-app-needs)).

If the key is lost, or the script stopped after GitHub created the App, generate a new key. The script's message gives these steps from GitHub's [Managing private keys for GitHub Apps](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/managing-private-keys-for-github-apps):

1. In the upper-right corner of any page on GitHub, click your profile picture.
2. Click **Your organizations**, then, to the right of the organization, click **Settings**.
3. In the left sidebar, click **Developer settings**, then **GitHub Apps**.
4. Next to the App, click **Edit**.
5. In the left sidebar, click **Credentials**, then **Key pairs**.
6. Click **New key**. GitHub downloads the private key to your computer as a PEM file, and keeps no copy of it.

The script doesn't save a key you generate this way. Keep the downloaded file as a key file, and keep it out of every repository and every cloud folder.

## Reference

`ruby github/register_app/register_app.rb --help` prints the script's manual, with every option and exit status.

| Option | Default | What it sets |
| --- | --- | --- |
| `--org ORG` | `setdef` | The organization: letters, digits, and hyphens. |
| `--name NAME` | `Cutter for ORG` | The App's name, at most 34 characters. |
| `--config FILE` | `github/github.yml` | The site file. A relative path is taken from the current folder, and one that starts with `~/` from your home folder. |
| `--op COMMAND` | `op` | The command to run in place of `op`, one that takes the same arguments, with any leading arguments, split as a shell splits them. |
| `-n`, `--dry-run` | off | Check the site file and `app_key`, print the manifest and each step, and do none of them. |
| `-h`, `--help` | | Print the manual. |

### `app_key` in the site file

`app_key` is a mapping with exactly one of two keys. This script writes the key there, and the new-repository script reads it back for a project file with `cutter_app: true`; the audit ignores it.

| Key | What it holds |
| --- | --- |
| `op_reference` | A 1Password secret reference, `op://VAULT/ITEM/FIELD`, to a vault that exists and an item that doesn't. Each name has only letters, digits, spaces, `-`, `_`, and `.`, and doesn't start with `-`, and FIELD is none of `App ID`, `App page`, and `notesPlain`, in any letter case. |
| `file` | The path of a file that doesn't exist, in a folder that does. A relative path is taken from the current folder, and one that starts with `~/` from your home folder. |

With `op_reference`, the script creates a Secure Note titled ITEM in the vault VAULT, with three fields:

| Label | Type | Value |
| --- | --- | --- |
| FIELD | concealed | The private key, every line of it. |
| `App ID` | text | The App's ID, such as `123456`. |
| `App page` | URL | The App's page, such as `https://github.com/apps/cutter-for-setdef`. |

`op read op://VAULT/ITEM/FIELD` prints the key. `op` finds a secret reference's field by its label or its ID, ignoring letter case ([Secret reference syntax](https://www.1password.dev/cli/secret-reference-syntax)), and `op` 2.42.0 refuses a reference that more than one field matches, saying "more than one field matched the secret reference". So the script makes the item a Secure Note, a category whose only built-in field is its notes, rather than one such as Login, whose built-in fields include `password` ([Item fields](https://www.1password.dev/cli/item-fields)).

### The App

The script registers an App with these settings, sent to GitHub as the manifest's fields:

| Field | Value | Meaning |
| --- | --- | --- |
| `name` | `Cutter for setdef` | The App's name. |
| `url` | `https://github.com/setdef` | The App's homepage, which GitHub requires. The organization's page serves. |
| `public` | `false` | Only the organization that owns the App can install it. |
| `default_permissions` | `contents: write`, `workflows: write` | Write access to the repository's files, and to its Actions files in `.github/workflows` ([Choosing permissions for a GitHub App](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/choosing-permissions-for-a-github-app)). |
| `redirect_url` | `https://github.com/organizations/setdef/settings/apps` | Where GitHub sends your browser once the App exists, with the code and the state in the address. |

The manifest leaves out `hook_attributes`, so it asks for no webhook: Cutter uses the App to act on repositories and needs no events from GitHub. It leaves out `default_events` too.

GitHub takes names of up to 34 characters, unique across GitHub, and shows the name in lowercase with spaces replaced by `-` when the App acts, so `Cutter for setdef` shows as `cutter-for-setdef` ([Registering a GitHub App](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app)). The script refuses a longer name before it opens anything. "Cutter for ORG" is longer than 34 characters for an organization name of more than 23 characters; pass `--name` for such an organization.

### Why only the repositories that use it

The App can write to a repository's files and to its workflows, and a workflow can read the repository's secrets. Anyone who holds the private key can act as the App on every repository it is installed on. With the App installed on only the repositories that use Cutter, whoever holds the key can act on only those. With **All repositories**, they can act on every repository in the organization. Whatever you choose, GitHub gives every installed App read access to all public repositories ([Installing your own GitHub App](https://docs.github.com/en/apps/using-github-apps/installing-your-own-github-app)).

To add a repository later, open the organization's Settings, click GitHub Apps under Third-party Access, then Configure beside the App, and pick it under Repository access ([Reviewing and modifying installed GitHub Apps](https://docs.github.com/en/apps/using-github-apps/reviewing-and-modifying-installed-github-apps)). For a project file with `cutter_app: true`, the new-repository script checks whether the App is installed on the repository. An installation on all of the organization's repositories needs nothing more. For an installation on selected repositories, the script's report gives that page's address when the repository isn't among them, and the script doesn't add the repository itself ([why](../new_repo_setup/README.md#why-a-repository-is-added-to-a-selected-installation-by-hand)).

### A key file on Windows

Ruby on Windows doesn't apply a file's mode, so the script can't make a key file readable by you alone. The file takes the permissions of its folder instead. A folder under your user folder, such as `C:\Users\you\keys`, takes its permissions from your user folder, which only you, the administrators, and the system can open by default. Keep the key there, and the report adds a "To do" line that says so. A folder elsewhere, such as one at the top of a drive, may be open to every account on the computer.

### What the script does

The script runs each `op` command as an argument list, without a shell, gives it 120 seconds, and throws away what it prints on standard output, which for `op item get` would be the item. Before each one, it says on standard error what it is about to do. `op vault get` writes to your terminal on standard error, so that a prompt to sign in or unlock 1Password, and any message, reaches you. The script reads what `op item get` and `op item create` write there, since it has to, and never lets it reach your terminal unread. The code, the private key, the client secret, and the webhook secret never appear in the script's output, its messages, or a dry run.

#### 1. Check where the key goes

The script stops with exit status 2 when the site file is missing, has no `app_key`, or has one that isn't exactly one of `op_reference` and `file`, or when GitHub would refuse the organization or the App's name. It checks all of this in a dry run too.

With `op_reference`, it then runs:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
op vault get Private
op item get 'Cutter for setdef' --vault Private
```
<!-- SPDX-SnippetEnd -->

Both commands get your terminal as their standard input, so `op` can ask you to sign in or unlock 1Password. The first fails when `op` is missing, signed out, or locked, or when the vault doesn't exist; `op` says why on your terminal, and the script stops with exit status 2. The second succeeds when the vault has an item of that name, and the script stops with exit status 2 then too. The script takes the item to be missing only when `op` fails and says that it "isn't an item", which is how `op` 2.42.0 words it; when `op` fails for another reason, the script stops with exit status 2 and gives `op`'s message. A dry run runs both commands, as the forum runbook's dry run reads its API key through `op`: a dry run that passes means the real run gets past this step.

With `file`, the script stops with exit status 2 when the key file exists, or its folder doesn't. A real run then creates the key file, empty, only if it doesn't exist, and writes the key only to that file, never through a link that another program puts at its path. The file is readable and writable by you alone (mode 600) on macOS and Linux. When the script can't create it, for example because you can't write to its folder, it stops with exit status 2 before it opens or registers anything. The script keeps the file for the rest of the run. When the run stops before a key is written, because you decline to open the browser, end the input, press Ctrl-C, or GitHub refuses the code or gives no answer, the script removes the empty file it created, and no other file. When the system won't let it remove that file, the script says so on standard error, with the file's path, and the run ends as it would have: the file stays, and you delete it. A dry run creates nothing.

#### 2. Write the page and open it

The script makes a new folder in the system's temporary folder, readable by you alone, and writes `register_app.html` there. The page holds a form, posted when you click its button, that sends the manifest to GitHub with a state, an unguessable random string, in the address:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```html
<form action="https://github.com/organizations/setdef/settings/apps/new?state=STATE" method="post">
<input type="hidden" name="manifest" value="{&quot;name&quot;:&quot;Cutter for setdef&quot;, …}">
<button type="submit">Register on GitHub</button>
</form>
```
<!-- SPDX-SnippetEnd -->

GitHub's manifest flow starts with a `POST` of a form field named `manifest`, from your browser ([Registering a GitHub App from a manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest)), so the script can't send it for you. GitHub's example fills the field with JavaScript. This page has the manifest already in the field, so your browser runs no script for it.

The script prints the page's path, waits for Enter, and runs `open PAGE` (`explorer.exe` on Windows, `xdg-open` elsewhere), as an argument list with no shell. It doesn't wait for the browser. When the command can't start, the script says so, and you open the page yourself.

#### 3. Take the code from the address

GitHub sends your browser to the `redirect_url` with a temporary `code` and the `state` in the address. The script reads the address you paste, and refuses it, and asks again, when it isn't on `https://github.com`, when its state differs from this run's, or when it has no code. A different state means the address came from another registration. Once it has the code, or when you stop, the script deletes the page and its folder.

#### 4. Trade the code for the App's ID and key

With `op_reference`, the script first runs `op vault get Private` again, with your terminal as its standard input and standard error, as in step 1. When it fails, the script says so, and waits for Enter to run it again, or for the end of the input to stop with exit status 1. A Ctrl-C at that prompt, or while `op vault get` runs, gets the same message, and the script then ends as Ctrl-C does. It sends GitHub the code only once `op vault get` succeeds, so that 1Password has just approved `op` when the key arrives.

The script says on standard error that it is about to ask GitHub, then sends:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```http
POST https://api.github.com/app-manifests/CODE/conversions
Accept: application/vnd.github+json
```
<!-- SPDX-SnippetEnd -->

This is the REST call "Create a GitHub App from a manifest" ([REST API endpoints for GitHub Apps](https://docs.github.com/en/rest/apps/apps#create-a-github-app-from-a-manifest)). The script sends no token: the code is its only credential. It gives the request 30 seconds each to connect, send, and read. GitHub answers 201 with the App's `id`, `slug`, `html_url`, and `pem`, the private key, along with its client secret and any webhook secret, which the script drops. Any other answer, or none, stops the script with exit status 1, and says that GitHub may already have created the App, and gives the steps to generate a new key.

#### 5. Save the key

With `op_reference`, the script runs `op item create` and sends it the item as JSON on standard input, so that the key is in no process's arguments and on no disk:

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```zsh
op item create --vault Private - < item.json
```
<!-- SPDX-SnippetEnd -->

<!--
SPDX-SnippetBegin
SPDX-License-Identifier: MIT-0
SPDX-SnippetCopyrightText: 2026 setdef
-->
```json
{
  "title": "Cutter for setdef",
  "category": "SECURE_NOTE",
  "fields": [
    { "type": "CONCEALED", "label": "private key", "value": "-----BEGIN RSA PRIVATE KEY-----\n…\n-----END RSA PRIVATE KEY-----\n" },
    { "type": "STRING", "label": "App ID", "value": "123456" },
    { "type": "URL", "label": "App page", "value": "https://github.com/apps/cutter-for-setdef" }
  ]
}
```
<!-- SPDX-SnippetEnd -->

`item.json` stands for what the script sends; the script writes no such file. `op item create -` reads an item JSON template from standard input, and 1Password's documentation says to use a template, not arguments, for sensitive values, since other processes can see arguments ([Create an item](https://www.1password.dev/cli/item-create), [Item JSON template](https://www.1password.dev/cli/item-template-json)). Before each try, the script runs `op item get 'Cutter for setdef' --vault Private`, as in step 1, and creates the item only when `op` says it "isn't an item". Before each try after the first, it also runs `op vault get Private`, with your terminal as its standard error, so that `op` can ask you to approve it again. When a try fails, the script gives `op`'s message, unless the message holds part of the key, says it still holds the key in memory only, and waits for Enter to try again. When the input ends instead, the script runs `op item get` once, in the same way as the check before each try, and stops with exit status 1. It names the App, and says what the item's state calls for: the steps to generate a new key when the item isn't there, the line-count check under [Register the App](#register-the-app) first when it is, and both when `op item get` fails. A Ctrl-C while `op` runs one of these commands stops that `op`. The script then names the App, says `op` may have saved the item before it stopped, and says to check the item with the line-count check under [Register the App](#register-the-app) before you generate a new key, and it ends as Ctrl-C does. It never prints the key, and doesn't fall back to a file.

When the item exists after an `op item create` of the run failed, `op` may have saved the item before it failed. A second item of the same name would leave a secret reference that matches two items, so the script creates none. It stops with exit status 1, names the App, and says to check the item with the line-count check under [Register the App](#register-the-app), and to generate a new key if the check prints `1` or fails. When an item of that name appears before the run's first `op item create`, someone else made it, so the script leaves it alone, says to rename it in 1Password, and waits for Enter to try again.

With `file`, the script writes the key to the file it created in step 1, and keeps it. When another program has replaced that file, or put a link in its place, during the run, the script leaves the other file or link alone, stops with exit status 1, and names the App, so you can generate a new key.

#### 6. Report, and offer the installation page

On standard output the script prints the report: "Changed" for the App it registered and the key it saved, and "To do" for installing the App, with the address of its installation page, and for keeping the key. For a key file on Windows it adds the line about the file's folder. It then offers to open `https://github.com/apps/SLUG/installations/new`, the page where you pick the repositories.
