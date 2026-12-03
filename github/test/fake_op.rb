# frozen_string_literal: true

require "json"
require "shellwords"

# 1Password and its CLI, `op`, in memory. It is the port that
# RepoSetup::OnePasswordItem runs `op` through: `call(*args, input:)` and
# `interactive(*args)` answer the commands the script runs, with what op
# 2.42.0 says on standard error, and return a RepoSetup::OpCommand::Result.
# `call` puts what op says in the Result; `interactive` writes it to
# `terminal`, the person's standard error. `calls` lists the arguments of
# each command, `interactive_calls` those of the commands run with
# `interactive`, and `inputs` what each command got on standard input.
class FakeOp
  attr_reader :calls, :interactive_calls, :inputs, :items, :terminal
  attr_writer :signed_in

  # `vaults` are the vaults the account has. `signed_in` false makes every
  # command fail as op does with no account signed in. `create_error`, when
  # given, is what `op item create` says as it fails, every time;
  # `create_errors` is what it says on each try in turn, and it succeeds
  # once they run out. `saved_anyway` makes a failed `op item create` save
  # the item all the same, as when op loses its answer from 1Password.
  def initialize(vaults: ["Private"], signed_in: true, create_error: nil, create_errors: [], saved_anyway: false)
    @vaults = vaults
    @signed_in = signed_in
    @create_error = create_error
    @create_errors = create_errors.dup
    @saved_anyway = saved_anyway
    @items = []
    @calls = []
    @interactive_calls = []
    @inputs = []
    @terminal = StringIO.new
    @interrupts = {}
    @runs = Hash.new(0)
  end

  # Makes the `nth` run of the command with the arguments `args` raise
  # Interrupt, before it does anything else.
  def interrupt_on(*args, nth: 1)
    @interrupts[args] = nth
    self
  end

  # An item already in `vault`, titled `title`.
  def with_item(vault, title)
    @items << { "vault" => vault, "title" => title, "fields" => [] }
    self
  end

  def words(*args) = Shellwords.join(["op", *args])

  def call(*args, input: nil)
    @calls << args
    @inputs << input
    @runs[args] += 1
    raise Interrupt if @interrupts[args] == @runs[args]

    return failed("You are not currently signed in. Please run `op signin --help` for instructions") unless @signed_in

    case args
    in ["vault", "get", vault] then get_vault(vault)
    in ["item", "get", title, "--vault", vault] then get_item(title, vault)
    in ["item", "create", "--vault", vault, "-"] then create(vault, input)
    end
  end

  def interactive(*args)
    @interactive_calls << args
    result = call(*args)
    @terminal.write(result.error)
    RepoSetup::OpCommand::Result.new(success: result.success?, error: "")
  end

  # What `op read -n REFERENCE` prints: the value of the field whose label
  # matches, in the item whose title matches, in the vault, ignoring case as
  # secret references do. Raises when no field, or more than one, matches.
  def read(reference)
    vault, title, label = reference.delete_prefix("op://").split("/")
    item = find(title, vault) or raise "no item matched the secret reference query"
    fields = item["fields"].select { |field| field["label"].casecmp?(label) || field["id"].to_s.casecmp?(label) }
    raise "the field #{label} matched #{fields.size} fields" unless fields.size == 1

    fields.first.fetch("value")
  end

  # The item titled `title` in `vault`, as the script sent it.
  def item(vault, title) = find(title, vault)

  private

  def vault?(name) = @vaults.any? { |vault| vault.casecmp?(name) }

  def get_vault(vault)
    vault?(vault) ? done : failed("#{vault.inspect} isn't a vault in this account. Specify the vault with its ID or name.")
  end

  def find(title, vault) = @items.find { |item| item["vault"].casecmp?(vault) && item["title"].casecmp?(title) }

  def get_item(title, vault)
    return failed("#{vault.inspect} isn't a vault in this account. Specify the vault with its ID or name.") unless vault?(vault)
    matches = @items.count { |item| item["vault"].casecmp?(vault) && item["title"].casecmp?(title) }
    return failed("More than one item matches #{title.inspect}. Try again and specify the item by its ID: ") if matches > 1
    return done if matches == 1

    failed("#{title.inspect} isn't an item in the #{vault.inspect} vault. Specify the item with its UUID, name, or domain.")
  end

  def create(vault, input)
    error = @create_error || @create_errors.shift
    @items << JSON.parse(input).merge("vault" => vault) if error.nil? || @saved_anyway
    error ? failed(error) : done
  end

  def done = RepoSetup::OpCommand::Result.new(success: true, error: "")
  def failed(message) = RepoSetup::OpCommand::Result.new(success: false, error: "[ERROR] 2026/12/02 10:00:00 #{message}\n")
end
