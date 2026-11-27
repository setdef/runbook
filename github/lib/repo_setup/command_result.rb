# frozen_string_literal: true

module RepoSetup
  # What a command printed, and whether it succeeded.
  CommandResult = Data.define(:stdout, :stderr, :success) do
    def success? = success
  end
end
