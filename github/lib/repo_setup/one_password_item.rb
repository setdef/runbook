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

    # What `op item get` found: the item is in the vault (`state` is :found),
    # it isn't (:missing), or `op` couldn't say (:unknown). `reason` says why
    # for the last, and is nil for the others.
    Lookup = Data.define(:state, :reason) do
      def found? = state == :found
      def missing? = state == :missing
    end

    # One reservation of the item, which `reserve` yields, and the only place
    # that creates it. It keeps what its tries did, so that a later
    # reservation of the same item starts with none of it. It also holds the
    # questions put to `op` about the vault and the item, which the item's
    # `check` asks through a reservation of its own that nobody saves a key in.
    class Reserved
      # How many characters of the key in a row count as part of it.
      KEY_PART = 12

      # `reference` is an OpReference; `op` runs the 1Password CLI, as an
      # OpCommand does; `log` is where the script says what it is about to do.
      # `op vault get` may write to the person's terminal, so that a prompt to
      # sign in or unlock 1Password reaches them; the script reads what `op`
      # says only about the item, where it has to.
      def initialize(op:, reference:, log:)
        @op = op
        @reference = reference
        @log = log
        @tries = 0
        @created = false
      end

      # Raises UsageError unless `op` works, the vault exists, and it has no item
      # with the reference's name, so that the script stops before anything is
      # registered. Reads only whether each exists, and writes nothing.
      def check
        refuse_a_field_named_like_the_others
        result = reach_vault
        raise UsageError, "#{unreachable(result)}: install the 1Password CLI, op, sign in to 1Password or unlock it, or give " \
                          "op_reference a vault that exists, and run the script again" unless result.success?
        refuse_item(lookup)
      end

      # Raises KeyStoreUnavailable unless `op vault get` succeeds now, letting
      # `op` ask the person to sign in or unlock 1Password first. 1Password's
      # approval of `op` lapses after some minutes without a command, which a
      # person spends in the browser, so the script asks again just before
      # GitHub gives it the key, while stopping still costs nothing.
      def ready
        result = reach_vault
        raise KeyStoreUnavailable, "#{unreachable(result)}: sign in to 1Password or unlock it" unless result.success?
      end

      # Creates the item with the key of `app`, a RegisteredApp, sending it to
      # `op` on standard input, never in an argument, once `op item get`
      # finds no item of that name. Raises KeyStoreUnavailable, without the
      # key in its message, when `op` fails or an item of that name is in the
      # way; the caller may call it again, with the same `app`. A call after a
      # failed one first runs `op vault get`, as `ready` does, so that `op`
      # may ask the person to approve it again. Raises KeyMaybeSaved when the
      # item exists after an `op item create` of this reservation failed,
      # since `op` may have saved it after all, and never creates a second one.
      def save(app)
        @tries += 1
        ready if @tries > 1
        make_way
        result = create(app)
        return if result.success?

        @created = true
        unavailable("could not save the private key in 1Password as #{@reference}: #{shown(result.error, app.pem)}")
      end

      # The Lookup of the item once an `op item create` of this reservation has
      # failed, which `op` may have saved after all, and nil before that, when
      # an item in the vault isn't this run's to look after. Writes nothing.
      def lookup_after_failed_create
        return unless @created

        lookup(purpose: "check whether the vault #{@reference.vault} has an item named #{@reference.item} now")
      end

      # A sentence that tells the person how to check that 1Password gives the
      # key back whole. The command it gives prints the number of lines of the
      # key, never the key.
      def key_check = "Check that 1Password gives the key back whole: op read '#{@reference}' | wc -l"

      private

      def unavailable(reason) = raise(KeyStoreUnavailable, reason)

      # Raises unless the item is still missing.
      def make_way
        existing = lookup
        return if existing.missing?
        return unavailable(existing.reason) unless existing.found?
        raise KeyMaybeSaved, maybe_saved if @created

        unavailable(in_the_way)
      end

      def create(app)
        @log.puts "About to save the App's private key in 1Password as #{@reference}: " \
                  "#{@op.words('item', 'create', '--vault', @reference.vault, '-')}"
        @op.call("item", "create", "--vault", @reference.vault, "-", input: JSON.generate(item(app)))
      end

      def item(app)
        { "title" => @reference.item, "category" => "SECURE_NOTE",
          "fields" => [{ "type" => "CONCEALED", "label" => @reference.field, "value" => app.pem },
                       { "type" => "STRING", "label" => OTHER_FIELDS[0], "value" => app.id.to_s },
                       { "type" => "URL", "label" => OTHER_FIELDS[1], "value" => app.html_url }] }
      end

      def maybe_saved
        "op item create failed, but the vault #{@reference.vault} has an item named #{@reference.item} now, so op may have saved " \
          "the key after all. The script creates no second item. #{key_check}"
      end

      def in_the_way
        "1Password's vault #{@reference.vault} has an item named #{@reference.item} now, which this run didn't create: rename " \
          "that item in 1Password, so no key is overwritten"
      end

      # A Lookup of the item, by what `op item get` says, which is all the
      # script reads of the item. Writes nothing. `purpose` says what the script
      # is about to do, after "About to".
      def lookup(purpose: "check that the vault #{@reference.vault} has no item named #{@reference.item}")
        vault = @reference.vault
        result = run(purpose, "item", "get", @reference.item, "--vault", vault)
        return Lookup.new(:missing, nil) if missing?(result)
        return Lookup.new(:found, nil) if found?(result)

        Lookup.new(:unknown, "could not tell whether the vault #{vault} has an item named #{@reference.item}: #{result.error.strip}")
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

      def run(purpose, *args)
        @log.puts "About to #{purpose}: #{@op.words(*args)}"
        @op.call(*args)
      end

      # A secret reference that matches two fields of an item reads neither.
      def refuse_a_field_named_like_the_others
        return unless TAKEN_LABELS.any? { |label| label.casecmp?(@reference.field) }

        raise UsageError, "op_reference names the field #{@reference.field}, but the item holds the fields " \
                          "#{TAKEN_LABELS.join(', ')} too: give the key's field another name"
      end

      def refuse_item(lookup)
        return if lookup.missing?

        if lookup.found?
          raise UsageError, "1Password's vault #{@reference.vault} already has an item named #{@reference.item}: give " \
                            "op_reference an item that doesn't exist, so no key is overwritten"
        end

        raise UsageError, lookup.reason
      end

      # `op item get` says that it found no item only in its message.
      def missing?(result) = !result.success? && result.error.include?("isn't an item")

      def found?(result) = result.success? || result.error.include?("More than one item matches")

      # `op`'s message, unless it holds part of the key.
      def shown(error, pem)
        key = pem.lines.reject { |line| line.start_with?("-----") }.join.delete("\r\n")
        runs = error.scan(%r{[A-Za-z0-9+/=]{#{KEY_PART},}})
        return error.strip unless runs.any? { |run| run.chars.each_cons(KEY_PART).any? { |part| key.include?(part.join) } }

        "op's message held part of the key, so it isn't shown"
      end
    end

    # `reference` is an OpReference; `op` runs the 1Password CLI, as an
    # OpCommand does; `log` is where the script says what it is about to do.
    def initialize(reference, op:, log:)
      @reference = reference
      @op = op
      @log = log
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
    def check = reservation.check

    # Checks, as `check` does, and yields a Reserved to save the key with.
    # Returns what the block returns. Nothing is reserved in 1Password, so
    # nothing is given up when the block ends with no key saved.
    def reserve
      reserved = reservation
      reserved.check
      yield reserved
    end

    private

    def reservation = Reserved.new(op: @op, reference: @reference, log: @log)
  end
end
