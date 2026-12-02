# frozen_string_literal: true

module RepoSetup
  # The person at the keyboard: says things on `output` and reads what they
  # type from `input`, a line at a time.
  class Terminal
    def initialize(input:, output:)
      @input = input
      @output = output
    end

    def say(text) = @output.puts(text)

    # Waits for Enter. False when the input ends instead.
    def confirm(prompt) = !ask(prompt).nil?

    # The line typed, without the spaces around it, or nil when the input ends.
    def ask(prompt)
      @output.print "#{prompt} "
      @input.gets&.strip
    end
  end
end
