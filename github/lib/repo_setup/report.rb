# frozen_string_literal: true

module RepoSetup
  # What a run did, line by line. `to_s` says "Nothing to change." when no
  # line is a change. In a dry run the changes are worded as what would happen.
  class Report
    def initialize(dry_run:)
      @dry_run = dry_run
      @changes = []
      @unchanged = []
      @todo = []
      @drift = []
    end

    def changed(text) = @changes << text
    def unchanged(text) = @unchanged << text

    # `drift` says the line reports a difference from the right state, as
    # opposed to a job left for you or a clue.
    def todo(text, drift: false)
      @todo << text
      @drift << text if drift
    end

    # The lines the audit prints: each change that would be made, and each
    # "To do" that reports a difference.
    def differences
      @changes.map { |t| "Would change: #{t}" } + @drift.map { |t| "To do: #{t}" }
    end

    def to_s
      lines = @unchanged.map { |t| "Already: #{t}" }
      lines += @changes.map { |t| "#{@dry_run ? 'Would change' : 'Changed'}: #{t}" }
      lines << "Nothing to change." if @changes.empty?
      lines += @todo.map { |t| "To do: #{t}" }
      lines.join("\n")
    end
  end
end
