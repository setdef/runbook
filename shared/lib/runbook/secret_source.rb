# frozen_string_literal: true

# Code that the forum's and the GitHub runbooks' scripts share.
module Runbook
  # Where a site file says a secret is: either `op_reference`, a 1Password
  # secret reference such as op://VAULT/ITEM/FIELD, or `file`, a path as the
  # site file gives it. Exactly one of the two is set. An environment variable
  # is never a source, since every child process inherits the environment.
  SecretSource = Data.define(:op_reference, :file)

  # Reopened to give the value its constants and its parser.
  class SecretSource
    # What a 1Password secret reference starts with.
    OP_PREFIX = "op://"

    # The site file's entry for a secret says nothing a script can use. The
    # message names the entry's keys, never a value.
    class Invalid < StandardError; end

    # The source that `mapping`, the site file's entry under `key`, names.
    # Raises Invalid when the entry isn't a mapping, names neither source or
    # both, or holds a reference or a path that isn't one. `file_example` is
    # the path the message about a bad `file` gives as an example.
    def self.parse(mapping, key:, file_example:)
      raise Invalid, "#{key} must have op_reference or file" unless mapping.is_a?(Hash)

      source = new(op_reference: op_reference(mapping["op_reference"]), file: file(mapping["file"], file_example))
      return source if source.op_reference.nil? ^ source.file.nil?

      raise Invalid, "under #{key}, give op_reference or file, not both. An environment variable is not a source, " \
                   "since every child process inherits it."
    end

    def self.op_reference(reference)
      return reference if reference.nil? || (reference.is_a?(String) && reference.start_with?(OP_PREFIX))

      raise Invalid, "op_reference must be a secret reference such as op://VAULT/ITEM/FIELD"
    end

    def self.file(file, example)
      return file if file.nil? || (file.is_a?(String) && !file.empty?)

      raise Invalid, "file must be a path such as #{example}"
    end
    private_class_method :op_reference, :file
  end
end
