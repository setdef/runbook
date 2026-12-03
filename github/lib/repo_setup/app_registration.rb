# frozen_string_literal: true

require_relative "command_failed"
require_relative "key_not_saved"
require_relative "key_store_unavailable"
require_relative "manifest_conversion"
require_relative "opener"
require_relative "redirect_address"
require_relative "registration_page"

module RepoSetup
  # Registers a GitHub App through GitHub's manifest flow, with a person
  # doing at their browser what only a browser can: the script opens a local
  # page whose form posts the manifest to GitHub, the person creates the App
  # there and pastes back the address GitHub then shows, and the script
  # trades the code in it for the App's ID and private key. It writes the key
  # to the key file, prints the report, and offers to open the page where the
  # person installs the App.
  class AppRegistration
    # What the person does on GitHub to generate a new private key for an
    # organization's App: the steps of GitHub's "Managing private keys for
    # GitHub Apps", under "Generating private keys". Follows "generate a new
    # key" in a sentence.
    NEW_KEY_STEPS = "on GitHub: in the upper-right corner of any page, click your profile picture, then Your organizations, " \
                    "then Settings to the right of the organization; in the left sidebar, click Developer settings, then " \
                    "GitHub Apps; next to the App, click Edit; in the left sidebar, click Credentials, then Key pairs; click New key."

    # How the person ends the input, on each system.
    END_OF_INPUT = "(Ctrl-D, or Ctrl-Z then Enter on Windows)"

    # What the script says when the person types a blank line at the address prompt.
    NOTHING_TYPED = "Nothing typed. Paste the address, or end the input to stop #{END_OF_INPUT}."

    # `manifest` is an AppManifest; `key_store` is where the key goes, a
    # KeyFile or a OnePasswordItem; `terminal` a Terminal, `opener` an Opener, `conversion` a
    # ManifestConversion, and `report` a Report, on which the run lists what
    # it did. `new_state` makes the unguessable state; `tmpdir` is where the
    # page's folder goes.
    def initialize(manifest:, key_store:, terminal:, opener:, conversion:, report:, out:, new_state:, tmpdir:)
      @manifest = manifest
      @key_store = key_store
      @terminal = terminal
      @opener = opener
      @conversion = conversion
      @report = report
      @out = out
      @new_state = new_state
      @tmpdir = tmpdir
    end

    # Reserves the key's place first, so that the script stops before
    # anything is opened or registered when the key can't go there, and
    # gives the place up again when the run ends with no key saved.
    def call
      app = @key_store.reserve { |reserved| register(reserved) }
      report(app.install_url, "#{@manifest.name} in #{@manifest.org}: ID #{app.id}, slug #{app.slug}, #{app.html_url}")
      offer_installation(app.install_url)
    end

    # Prints the manifest and each step, and does none of them.
    def preview
      @key_store.check
      @out.puts "Would write a page that posts this manifest to #{@manifest.form_action('STATE')}:", @manifest.pretty_json
      @out.puts "Would run: #{[*@opener.command, 'PAGE'].join(' ')}",
                *@key_store.would_check.map { |command| "Would run: #{command}" },
                "Would run: POST #{format(ManifestConversion::URL, 'CODE')}",
                *@key_store.would_run.map { |command| "Would run: #{command}" },
                "Would run: #{[*@opener.command, 'https://github.com/apps/SLUG/installations/new'].join(' ')}"
      report("https://github.com/apps/SLUG/installations/new", "#{@manifest.name} in #{@manifest.org}")
    end

    private

    def register(reserved)
      state = @new_state.call
      code = RegistrationPage.new(@manifest, state).write(tmpdir: @tmpdir) { |page| code_from_browser(page, state) }
      until_available("stop", stopped_before_exchange) { reserved.ready }
      app = exchange(code)
      save_key(reserved, app)
      app
    end

    def code_from_browser(page, state)
      explain(page)
      raise CommandFailed, "Stopped before opening the browser. Nothing is registered." unless @terminal.confirm("Press Enter to open your browser.")

      open_in_browser(page)
      code_from_address(RedirectAddress.new(state))
    end

    def explain(page)
      @terminal.say <<~TEXT
        This registers the GitHub App #{@manifest.name} in the organization #{@manifest.org}, with write access to the contents and the workflow files of the repositories you install it on.

        1. Your browser opens a page on this computer. Click "Register on GitHub" there.
        2. On GitHub, check the App's name, then click "Create GitHub App".
        3. Once GitHub has created the App, copy the address from your browser's address bar, and paste it here.

        GitHub gives you one hour from step 1 to the end.
        If your browser doesn't open, open the page yourself: #{page}
      TEXT
    end

    def code_from_address(address)
      loop do
        text = @terminal.ask("Paste the address your browser shows after you create the App:")
        raise CommandFailed, no_address if text.nil?
        next @terminal.say(NOTHING_TYPED) if text.empty?

        return address.code(text)
      rescue RedirectAddress::Refused => error
        @terminal.say "#{error.message}. Paste the address your browser shows once GitHub has created the App."
      end
    end

    def no_address
      "The input ended before an address, so the script stopped. If you created the App, it has no saved private key: generate one #{NEW_KEY_STEPS}"
    end

    # Runs the block until it raises no KeyStoreUnavailable. After each such
    # error, says why and waits for Enter to run it again; when the input
    # ends instead, raises CommandFailed with `gave_up`. `ending` says what
    # ending the input does.
    def until_available(ending, gave_up)
      yield
    rescue KeyStoreUnavailable => error
      @terminal.say error.message
      raise CommandFailed, gave_up unless @terminal.confirm("Press Enter to try again, or end the input to #{ending} #{END_OF_INPUT}.")

      retry
    end

    def stopped_before_exchange
      "Stopped before asking GitHub for the App's private key. GitHub has created the App #{@manifest.name}, and the " \
        "script has no key for it: generate one #{NEW_KEY_STEPS}"
    end

    # The person has created the App by now, so whatever stops the exchange
    # may have left an App without a saved key.
    def exchange(code)
      @conversion.call(code)
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message.delete_suffix('.')}. GitHub may already have created the App #{@manifest.name}, " \
                           "and the script has no key for it. If it did, generate one #{NEW_KEY_STEPS}"
    end

    def save_key(reserved, app)
      reserved.save(app)
    rescue KeyNotSaved => error
      raise CommandFailed, "#{error.message}. GitHub registered the App #{app.name}, ID #{app.id}, slug #{app.slug}, " \
                           "and keeps no copy of its private key: generate a new one #{NEW_KEY_STEPS}"
    end

    def report(install_url, app_text)
      @report.changed("registered the GitHub App #{app_text}")
      @report.changed(@key_store.saved)
      @report.todo("install the App on the repositories that use it, and on no others: #{install_url}")
      @key_store.keeping.each { |line| @report.todo(line) }
      @out.puts @report
    end

    def offer_installation(install_url)
      return unless @terminal.confirm("Press Enter to open the installation page, where you pick the repositories.")

      open_in_browser(install_url)
    end

    def open_in_browser(target)
      @opener.call(target)
    rescue Opener::Failed => error
      @terminal.say "Could not open your browser (#{error.message}). In your browser, open #{target}"
    end
  end
end
