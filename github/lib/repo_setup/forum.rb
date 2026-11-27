# frozen_string_literal: true

module RepoSetup
  # The forum, which answers with a page for each category it has. The
  # request carries no key: a category's `show.json` is public.
  class Forum
    def initialize(runner:, url:)
      @runner = runner
      @url = url
    end

    # The address of a category's page.
    def category_address(slug) = "#{@url}/c/#{slug}/show.json"

    # What the forum answered for the category: an HTTP status such as "200"
    # or "404", or the error when it gave no answer.
    def category_answer(slug)
      result = @runner.call(["curl", "-sS", "-o", "/dev/null", "-w", "%{http_code}", category_address(slug)])
      result.success? ? result.stdout.strip : result.stderr.strip
    end
  end
end
