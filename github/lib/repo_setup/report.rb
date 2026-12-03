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
      @reminders = []
      @notes = []
    end

    # Whether the run changes nothing and reports what it would change.
    def dry_run? = @dry_run

    def changed(text) = @changes << text
    def unchanged(text) = @unchanged << text

    # `drift` says the line reports a difference from the right state, as
    # opposed to a job left for you or a clue.
    # `audit` says the audit prints the line although it is no difference.
    def todo(text, drift: false, audit: false)
      @todo << text
      @drift << text if drift
      @reminders << text if audit
    end

    # A line the audit prints as it is, such as what it did not check. It is
    # no difference, and it is no job for you.
    def note(text) = @notes << text

    # The lines that the audit prints although nothing has drifted: the "To do"
    # lines, then the notes.
    def reminders = @reminders.map { |t| "To do: #{t}" } + @notes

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
