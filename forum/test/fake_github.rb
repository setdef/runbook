# frozen_string_literal: true

# GitHub's public API in memory. It is the github gateway port:
# `call(request)` returns a ForumSetup::Response, 200 for a repository it
# has and 404 for any other. `requests` lists what it received.
class FakeGithub
  attr_reader :requests

  def initialize
    @requests = []
    @repositories = []
    @failure = nil
  end

  def with_repository(slug)
    @repositories << slug
    self
  end

  # Makes every call fail as though the network did.
  def fail_with(message)
    @failure = message
  end

  def call(request)
    @requests << request
    raise ForumSetup::RequestFailed, @failure if @failure

    slug = request.path.delete_prefix("/repos/")
    ForumSetup::Response.new(status: @repositories.include?(slug) ? 200 : 404, body: "{}")
  end
end
