# frozen_string_literal: true

require "json"
require_relative "key_maybe_saved"
require_relative "key_not_saved"
require_relative "key_store_unavailable"
require_relative "op_command"
require_relative "usage_error"

module RepoSetup
  # The 1Password item that receives a GitHub App's private key, named by a
  # secret reference, op://VAULT/ITEM/FIELD. The item must not exist yet: the
  # script never overwrites an item, since the one in the way may hold another
  # App's only copy of its key. The item is a Secure Note titled ITEM, with
  # the key in a concealed field labeled FIELD, where `op read` finds it, and
  # the App's ID and page in the fields beside it.
  class OnePasswordItem
    # The labels of the fields beside the key.
    OTHER_FIELDS = ["App ID", "App page"].freeze

    # The labels a secret reference to the key may not use: the fields beside
    # it, and the notes, which 1Password labels notesPlain in every item.
    TAKEN_LABELS = [*OTHER_FIELDS, "notesPlain"].freeze

    # The note that `reserve` yields, which saves the key.
    class Reserved
      def initialize(item) = @item = item

      # Raises KeyStoreUnavailable unless 1Password answers now, as OnePasswordItem#ready does.
      def ready = @item.ready

      # Creates the item with the key of `app`, a RegisteredApp, as
      # OnePasswordItem#create does.
      def save(app) = @item.create(app)
    end

    # `reference` is an OpReference; `op` runs the 1Password CLI, as an
    # OpCommand does; `log` is where the script says what it is about to do.
    # `op vault get` may write to the person's terminal, so that a prompt to
    # sign in or unlock 1Password reaches them; the script reads what `op`
    # says only about the item, where it has to.
    def initialize(reference, op:, log:)
      @reference = reference
      @op = op
      @log = log
      @tries = 0
      @created = false
    end

    def to_s = @reference.to_s

    # The commands that check, just before the key exists, that the item can
    # take it, for a dry run.
    def would_check = [@op.words("vault", "get", @reference.vault)]

    # The commands that saving the key runs, for a dry run.
    def would_run = [@op.words("item", "create", "--vault", @reference.vault, "-")]

    # What a run that saved the key did, for the report.
    def saved = "saved its private key in 1Password as #{@reference}"

    # What the person has to do to keep the key, for the report's "To do" lines.
    def keeping
      ["keep the item #{@reference.item} in the 1Password vault #{@reference.vault} until each repository that uses " \
       "the App has the key: GitHub keeps no copy of the private key"]
    end

    # Raises UsageError unless `op` works, the vault exists, and it has no item
    # with the reference's name, so that the script stops before anything is
    # registered. Reads only whether each exists, and writes nothing.
    def check
      refuse_a_field_named_like_the_others
      vault = @reference.vault
      result = reach_vault
      raise UsageError, "#{unreachable(result)}: install the 1Password CLI, op, sign in to 1Password or unlock it, or give " \
                        "op_reference a vault that exists, and run the script again" unless result.success?
      refuse_item(run("check that the vault #{vault} has no item named #{@reference.item}",
                      "item", "get", @reference.item, "--vault", vault))
    end

    # Checks, as `check` does, and yields a Reserved to save the key with.
    # Returns what the block returns. Nothing is reserved in 1Password, so
    # nothing is given up when the block ends with no key saved.
    def reserve
      check
      yield Reserved.new(self)
    end

    # Raises KeyStoreUnavailable unless `op vault get` succeeds now, letting
    # `op` ask the person to sign in or unlock 1Password first. 1Password's
    # approval of `op` lapses after some minutes without a command, which a
    # person spends in the browser, so the script asks again just before
    # GitHub gives it the key, while stopping still costs nothing. Use
    # Reserved#ready.
    def ready = reach_vault_or_raise

    # Creates the item, sending it to `op` on standard input, never in an
    # argument, once `op item get` finds no item of that name. Use
    # Reserved#save. Raises KeyStoreUnavailable, without the key in its
    # message, when `op` fails or an item of that name is in the way; the
    # caller may call it again, with the same `app`. A call after a failed
    # one first runs `op vault get`, as `ready` does, so that `op` may ask the
    # person to approve it again. Raises KeyMaybeSaved when the item exists
    # after an `op item create` of this run failed, since `op` may have saved
    # it after all, and never creates a second one.
    def create(app)
      @tries += 1
      reach_vault_or_raise if @tries > 1
      make_way
      result = run("save the App's private key in 1Password as #{@reference}", "item", "create", "--vault", @reference.vault, "-",
                   input: JSON.generate(item(app)))
      return if result.success?

      @created = true
      unavailable("could not save the private key in 1Password as #{@reference}: #{shown(result.error, app.pem)}")
    end

    private

    def unavailable(reason) = raise(KeyStoreUnavailable, reason)

    def reach_vault_or_raise
      result = reach_vault
      unavailable("#{unreachable(result)}: sign in to 1Password or unlock it") unless result.success?
    end

    # Raises unless the item is still missing.
    def make_way
      result = run("check that the vault #{@reference.vault} has no item named #{@reference.item}",
                   "item", "get", @reference.item, "--vault", @reference.vault)
      return if missing?(result)
      return unavailable(unknown(result)) unless found?(result)
      raise KeyMaybeSaved, maybe_saved if @created

      unavailable(in_the_way)
    end

    def maybe_saved
      "op item create failed, but the vault #{@reference.vault} has an item named #{@reference.item} now, so op may have saved " \
        "the key after all. The script creates no second item. Check that 1Password gives the key back whole, as step 7 of " \
        "the runbook says: op read '#{@reference}' | wc -l"
    end

    def in_the_way
      "1Password's vault #{@reference.vault} has an item named #{@reference.item} now, which this run didn't create: rename " \
        "that item in 1Password, so no key is overwritten"
    end

    def reach_vault
      vault = @reference.vault
      @log.puts "About to check that 1Password has the vault #{vault}: #{@op.words('vault', 'get', vault)}"
      @op.interactive("vault", "get", vault)
    end

    # What went wrong with `op vault get`: `op` said why on the person's
    # terminal, unless it couldn't start or ran too long.
    def unreachable(result)
      reason = result.error.strip
      "#{@op.words('vault', 'get', @reference.vault)} failed#{reason.empty? ? ', and op says why above' : ": #{reason}"}"
    end

    def run(purpose, *args, input: nil)
      @log.puts "About to #{purpose}: #{@op.words(*args)}"
      @op.call(*args, input: input)
    end

    def item(app)
      { "title" => @reference.item, "category" => "SECURE_NOTE",
        "fields" => [{ "type" => "CONCEALED", "label" => @reference.field, "value" => app.pem },
                     { "type" => "STRING", "label" => OTHER_FIELDS[0], "value" => app.id.to_s },
                     { "type" => "URL", "label" => OTHER_FIELDS[1], "value" => app.html_url }] }
    end

    # A secret reference that matches two fields of an item reads neither.
    def refuse_a_field_named_like_the_others
      return unless TAKEN_LABELS.any? { |label| label.casecmp?(@reference.field) }

      raise UsageError, "op_reference names the field #{@reference.field}, but the item holds the fields " \
                        "#{TAKEN_LABELS.join(', ')} too: give the key's field another name"
    end

    def refuse_item(result)
      return if missing?(result)

      if found?(result)
        raise UsageError, "1Password's vault #{@reference.vault} already has an item named #{@reference.item}: give " \
                          "op_reference an item that doesn't exist, so no key is overwritten"
      end

      raise UsageError, unknown(result)
    end

    # `op item get` says that it found no item only in its message.
    def missing?(result) = !result.success? && result.error.include?("isn't an item")

    def found?(result) = result.success? || result.error.include?("More than one item matches")

    def unknown(result)
      "could not tell whether the vault #{@reference.vault} has an item named #{@reference.item}: #{result.error.strip}"
    end

    # How many characters of the key in a row count as part of it.
    KEY_PART = 12

    # `op`'s message, unless it holds part of the key.
    def shown(error, pem)
      key = pem.lines.reject { |line| line.start_with?("-----") }.join.delete("\r\n")
      runs = error.scan(%r{[A-Za-z0-9+/=]{#{KEY_PART},}})
      return error.strip unless runs.any? { |run| run.chars.each_cons(KEY_PART).any? { |part| key.include?(part.join) } }

      "op's message held part of the key, so it isn't shown"
    end
  end
end
