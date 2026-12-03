# frozen_string_literal: true

module RepoSetup
  # The forum, which answers with a page for each category it has. The
  # request carries no key: a category's `show.json` is public. It says on
  # `log` what it is about to ask before it asks, in a dry run too, and gives
  # the request a time limit, so the script never waits on the forum forever.
  class Forum
    # How long, in seconds, `curl` may take over the whole request. The
    # forum script gives each of its requests the same.
    TIMEOUT = 30

    def initialize(runner:, url:, log:)
      @runner = runner
      @url = url
      @log = log
    end

    # The address of a category's page.
    def category_address(slug) = "#{@url}/c/#{slug}/show.json"

    # What the forum answered for the category: an HTTP status such as "200"
    # or "404", or the error when it gave no answer.
    def category_answer(slug)
      @log.puts "About to ask the forum whether the category #{slug} exists: GET #{category_address(slug)}"
      result = @runner.call(["curl", "-sS", "--max-time", TIMEOUT.to_s, "-o", "/dev/null", "-w", "%{http_code}", category_address(slug)])
      result.success? ? result.stdout.strip : result.stderr.strip
    end
  end
end
