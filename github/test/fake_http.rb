# frozen_string_literal: true

# Stands in for RepoSetup::HttpPost: answers every request with `response`,
# or raises `error`, and keeps the requests it got.
class FakeHttp
  attr_reader :requests

  def self.answering(status, body) = new(response: RepoSetup::HttpPost::Response.new(status: status, body: body))

  def initialize(response: nil, error: nil)
    @response = response
    @error = error
    @requests = []
  end

  def call(uri, headers)
    @requests << [uri, headers]
    raise @error if @error

    @response
  end
end
