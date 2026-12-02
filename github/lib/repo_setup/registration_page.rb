# frozen_string_literal: true

require "cgi/escape"
require "fileutils"
require "tmpdir"

module RepoSetup
  # The local web page that starts GitHub's App manifest flow: a form whose
  # button posts the manifest to GitHub, with the state that GitHub sends
  # back. GitHub takes the manifest only as a form posted from a browser, so
  # the page has to exist as a file for the browser to open.
  class RegistrationPage
    # The name of the page's file.
    FILE_NAME = "register_app.html"

    def initialize(manifest, state)
      @manifest = manifest
      @state = state
    end

    def html
      name = CGI.escapeHTML(@manifest.name)
      <<~HTML
        <!DOCTYPE html>
        <html lang="en">
        <head><meta charset="utf-8"><title>Register #{name}</title></head>
        <body>
        <h1>Register the GitHub App #{name} in #{CGI.escapeHTML(@manifest.org)}</h1>
        <p>The button sends GitHub this App's settings. On GitHub, check the name, then click Create GitHub App.</p>
        <form action="#{CGI.escapeHTML(@manifest.form_action(@state))}" method="post">
        <input type="hidden" name="manifest" value="#{CGI.escapeHTML(@manifest.to_json)}">
        <button type="submit">Register on GitHub</button>
        </form>
        </body>
        </html>
      HTML
    end

    # Writes the page into a new folder in `tmpdir` that only this account
    # can open, yields the page's path, and removes the folder afterward,
    # also when the block raises.
    def write(tmpdir: Dir.tmpdir)
      Dir.mktmpdir("register_app", tmpdir) do |dir|
        path = File.join(dir, FILE_NAME)
        File.binwrite(path, html)
        yield path
      end
    end
  end
end
