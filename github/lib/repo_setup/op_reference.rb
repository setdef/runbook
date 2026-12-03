# frozen_string_literal: true

module RepoSetup
  # A 1Password secret reference to a field that is in no section of its item:
  # op://VAULT/ITEM/FIELD, which `op read` reads.
  OpReference = Data.define(:vault, :item, :field)

  # Reopened to give the value its parser.
  class OpReference
    # The text is not op://VAULT/ITEM/FIELD with names 1Password takes.
    class Invalid < StandardError; end

    # A name in a secret reference: 1Password's secret references take
    # letters, digits, `-`, `_`, `.`, and spaces, and name anything else by
    # its ID, which an item that doesn't exist yet doesn't have.
    NAME = "[A-Za-z0-9_. -]+"

    # The whole of a reference to a field outside any section.
    PATTERN = %r{\Aop://(#{NAME})/(#{NAME})/(#{NAME})\z}

    # The reference that `text` spells. Raises Invalid when it isn't one, or
    # when a name starts with -: `op` takes an argument that starts with -
    # for an option, and - alone for its standard input, and the script
    # passes the vault and the item to `op` as arguments. The field gets the
    # same rule, so that every name follows one.
    def self.parse(text)
      match = PATTERN.match(text.to_s)
      unless match
        raise Invalid, "op_reference must be op://VAULT/ITEM/FIELD, where each name has only letters, digits, spaces, " \
                       "-, _, and ., the characters a 1Password secret reference takes"
      end

      names = { vault: match[1], item: match[2], field: match[3] }
      part, = names.find { |_, name| name.start_with?("-") }
      if part
        raise Invalid, "op_reference's #{part} starts with -. op reads an argument that starts with - as an option, and - " \
                       "alone as its standard input, so the script takes no name that starts with -: give the #{part} " \
                       "a name that starts with a letter, a digit, _, or ."
      end

      new(**names)
    end

    def to_s = "op://#{vault}/#{item}/#{field}"
  end
end
