# Registering the GitHub App for CI

setdef/Cutter acts on a project's repository as a GitHub App, with write access to the repository's contents and its workflow files, so the organization needs that App registered once. `github/register_app/register_app.rb` registers it through GitHub's App manifest flow ([Registering a GitHub App from a manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest)): the script prepares the App's settings, you create the App in your browser, and the script saves the App's private key to a file. You do this once for each organization. [What the script does](#what-the-script-does) shows each step, for seeing what it sends and where.

The examples register the App in `setdef` and save its key to `~/keys/cutter-for-setdef.pem`. Run every command from the root of this repository.

## Before you start

- An account that owns the organization. GitHub lets you register an App under an organization you own, or one that has made you a GitHub App manager for all its Apps ([Registering a GitHub App](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app)), but the manager role doesn't let you install Apps on the organization ([Adding and removing GitHub App managers in your organization](https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/adding-and-removing-github-app-managers-in-your-organization)), and in the last step you install it.
- A browser signed in to GitHub with that account, on the computer where you run the script.
- Ruby 3.2 or later. The script uses only Ruby's standard library, so there is nothing to install.
- An hour. GitHub's manifest flow has to finish within one hour ([Registering a GitHub App from a manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest)).

## Register the App

1. Make a folder for the key, under your home folder and outside every repository and every folder a cloud service copies:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   mkdir -m 700 ~/keys
   ```
   <!-- SPDX-SnippetEnd -->

   The script writes the key only to a file that doesn't exist yet, in a folder that does. It never overwrites a file, because the file in the way may hold another App's only copy of its key. A real run creates that file, empty, before it opens your browser.

2. Run the script with `--dry-run` to see the App's settings and each step. A dry run checks the options and the key file, and contacts no one, opens nothing, and writes nothing:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/register_app/register_app.rb --dry-run --key-file ~/keys/cutter-for-setdef.pem
   ```
   <!-- SPDX-SnippetEnd -->

   It prints the manifest it would send, then:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```text
   Would run: open PAGE
   Would run: POST https://api.github.com/app-manifests/CODE/conversions
   Would run: open https://github.com/apps/SLUG/installations/new
   Would change: registered the GitHub App Cutter for setdef in setdef
   Would change: wrote its private key to /Users/you/keys/cutter-for-setdef.pem
   To do: install the App on the repositories that use it, and on no others: https://github.com/apps/SLUG/installations/new
   To do: keep /Users/you/keys/cutter-for-setdef.pem until each repository that uses the App has the key, and out of every repository and cloud folder: GitHub keeps no copy of the private key
   ```
   <!-- SPDX-SnippetEnd -->

   `open` is the command that opens a page in your browser on macOS. On Windows the script runs `explorer.exe`, and elsewhere `xdg-open`.

3. Run it for real:

   <!--
   SPDX-SnippetBegin
   SPDX-License-Identifier: MIT-0
   SPDX-SnippetCopyrightText: 2026 setdef
   -->
   ```zsh
   ruby github/register_app/register_app.rb --key-file ~/keys/cutter-for-setdef.pem
   ```
   <!-- SPDX-SnippetEnd -->

   The script creates the empty key file, so a folder it can't write to stops it now, before anything is registered. It then prints the path of a page it wrote on your computer, and says "Press Enter to open your browser." Press Enter. If your browser doesn't open the page, open the path it printed.

4. On the page, click **Register on GitHub**. GitHub shows the App's name, which you can still change. Click **Create GitHub App**.

5. Copy the address from your browser's address bar, and paste it at the script's prompt. The script checks that the address is on `https://github.com` and comes from this run, and asks again when it doesn't, or when you press Enter with nothing typed. To stop instead, end the input (Ctrl-D, or Ctrl-Z then Enter on Windows). The script then asks GitHub for the App's ID and private key, writes the key to the file it created, and prints a report with the App's ID, slug, and page.

6. The script says "Press Enter to open the installation page, where you pick the repositories." Press Enter, choose **Only select repositories**, pick the repositories that use Cutter, and click **Install** ([Installing your own GitHub App](https://docs.github.com/en/apps/using-github-apps/installing-your-own-github-app)). [Why only the repositories that use it](#why-only-the-repositories-that-use-it) says why. To leave it for later, end the input instead (Ctrl-D, or Ctrl-Z then Enter on Windows): the report holds the page's address.

The script exits with status 0 when the App is registered and its key saved. It exits with 1 when you stop before the browser opens or end the input before you give an address, when GitHub refuses the code or gives no answer, or when the key can't be written. When it stops after you paste an address, the script says that GitHub may already have created the App, and gives the steps to generate a new key. It exits with 2, before it writes or opens anything, for bad usage: no `--key-file`, a key file that exists, that is in a folder that doesn't, or that the script can't create, or an organization or App name that GitHub would refuse. A run that is killed, with `kill -9` for example, can't remove the empty key file it made, so the next run exits with 2 and says the file may be left over from it: delete the file if it holds nothing.

## Afterward

Keep the key file until each repository that uses the App has the key, and keep it out of every repository and every cloud folder. GitHub stores only the public part of the key ([Managing private keys for GitHub Apps](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/managing-private-keys-for-github-apps)), so this file is the only copy. [setdef/runbook#3](https://github.com/setdef/runbook/issues/3) tracks the step that gives each repository the key.

If the key is lost, or the script stopped after GitHub created the App, generate a new key. The script's message gives these steps from GitHub's [Managing private keys for GitHub Apps](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/managing-private-keys-for-github-apps):

1. In the upper-right corner of any page on GitHub, click your profile picture.
2. Click **Your organizations**, then, to the right of the organization, click **Settings**.
3. In the left sidebar, click **Developer settings**, then **GitHub Apps**.
4. Next to the App, click **Edit**.
5. In the left sidebar, click **Credentials**, then **Key pairs**.
6. Click **New key**. GitHub downloads the private key to your computer as a PEM file. GitHub keeps no copy of it, so keep that file as you keep the key file.

## Reference

`ruby github/register_app/register_app.rb --help` prints the script's manual, with every option and exit status.

| Option | Default | What it sets |
| --- | --- | --- |
| `--org ORG` | `setdef` | The organization: letters, digits, and hyphens. |
| `--name NAME` | `Cutter for ORG` | The App's name, at most 34 characters. |
| `--key-file FILE` | none; required | Where to save the private key. A relative path is taken from the current folder, and one that starts with `~/` from your home folder. |
| `-n`, `--dry-run` | off | Print the manifest and each step, and do none of them. |
| `-h`, `--help` | | Print the manual. |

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

To add a repository later, open the organization's Settings, click GitHub Apps under Third-party Access, then Configure beside the App, and pick it under Repository access ([Reviewing and modifying installed GitHub Apps](https://docs.github.com/en/apps/using-github-apps/reviewing-and-modifying-installed-github-apps)).

### On Windows

Ruby on Windows doesn't apply a file's mode, so the script can't make the key file readable by you alone. The file takes the permissions of its folder instead. A folder under your user folder, such as `C:\Users\you\keys`, takes its permissions from your user folder, which only you, the administrators, and the system can open by default. Keep the key there, and the report adds a "To do" line that says so. A folder elsewhere, such as one at the top of a drive, may be open to every account on the computer.

### What the script does

#### 1. Check the options and reserve the key file

The script stops with exit status 2 when `--key-file` is missing, when the key file exists, when its folder doesn't, or when GitHub would refuse the organization or the App's name. It checks this in a dry run too, and a dry run creates nothing.

A real run then creates the key file, empty, only if it doesn't exist, and writes the key only to that file, never through a link that another program puts at its path. The file is readable and writable by you alone (mode 600) on macOS and Linux. When the script can't create it, for example because you can't write to its folder, it stops with exit status 2 before it opens or registers anything. The script keeps the file for the rest of the run. When the run stops before a key is written, because you decline to open the browser, end the input, press Ctrl-C, or GitHub refuses the code or gives no answer, the script removes the empty file it created, and no other file. When the system won't let it remove that file, the script says so on standard error, with the file's path, and the run ends as it would have: the file stays, and you delete it.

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

#### 5. Write the key

The script writes the key to the file it created in step 1, and keeps it. When another program has replaced that file, or put a link in its place, during the run, the script leaves the other file or link alone, stops with exit status 1, and names the App, so you can generate a new key.

#### 6. Report, and offer the installation page

On standard output the script prints the report: "Changed" for the App it registered and the file it wrote, and "To do" for installing the App, with the address of its installation page, and for keeping the key. On Windows it adds the line about the key file's folder. It then offers to open `https://github.com/apps/SLUG/installations/new`, the page where you pick the repositories.

The code, the private key, the client secret, and the webhook secret never appear in the script's output, its messages, or a dry run.
