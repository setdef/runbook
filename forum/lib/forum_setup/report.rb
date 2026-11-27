# frozen_string_literal: true

module ForumSetup
  # What a run did, line by line. `to_s` says "Nothing to change." when no
  # line is a change. In a dry run the changes are worded as what would happen.
  class Report
    def initialize(dry_run:)
      @dry_run = dry_run
      @changes = []
      @unchanged = []
      @todo = []
    end

    def changed(text) = @changes << text
    def unchanged(text) = @unchanged << text
    def todo(text) = @todo << text

    def to_s
      lines = @unchanged.map { |t| "Already: #{t}" }
      lines += @changes.map { |t| "#{@dry_run ? 'Would change' : 'Changed'}: #{t}" }
      lines << "Nothing to change." if @changes.empty?
      lines += @todo.map { |t| "To do: #{t}" }
      lines.join("\n")
    end
  end
end
