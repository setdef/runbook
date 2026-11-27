# frozen_string_literal: true

module ForumSetup
  # The comment block at the top of a script, without the comment marks.
  # `--help` prints it.
  class ManPage
    def initialize(script_path)
      @script_path = script_path
    end

    def to_s
      File.readlines(@script_path, chomp: true)
          .drop_while { |line| !line.start_with?("# ===") }
          .take_while { |line| line.start_with?("#") }
          .reject { |line| line.start_with?("# ===") }
          .map { |line| line.sub(/\A# ?/, "") }
          .join("\n") << "\n"
    end
  end
end
