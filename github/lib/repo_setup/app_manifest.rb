# frozen_string_literal: true

require "json"
require "uri"
require_relative "usage_error"

module RepoSetup
  # The manifest of the GitHub App that setdef's CI uses, for GitHub's App
  # manifest flow: an App private to the organization `org`, with write
  # access to the repositories' contents and workflow files, and no webhook.
  # `name` defaults to "Cutter for ORG".
  AppManifest = Data.define(:org, :name) do
    # GitHub takes App names of up to 34 characters ("Registering a GitHub App").
    NAME_LIMIT = 34
    # What an organization's name looks like: letters, digits, and hyphens.
    ORG_NAME = /\A[A-Za-z0-9-]+\z/
    # The access the App gets: write to the repositories' contents and workflow files.
    PERMISSIONS = { contents: "write", workflows: "write" }.freeze

    def initialize(org:, name: "Cutter for #{org}")
      raise UsageError, "#{org.inspect} is not an organization's name: use letters, digits, and hyphens" unless ORG_NAME.match?(org)
      raise UsageError, "the App needs a name" if name.strip.empty?
      raise UsageError, "#{name.inspect} is longer than the #{NAME_LIMIT} characters GitHub takes for an App's name: pass a shorter one with --name" if name.length > NAME_LIMIT

      super
    end

    # The fields GitHub reads, as a Hash. Cutter uses the App only for its token, so the
    # manifest has no hook_attributes and no default_events. GitHub sends the
    # browser to redirect_url with the code and the state once the App exists.
    def fields
      { name: name, url: "https://github.com/#{org}", public: false,
        default_permissions: PERMISSIONS, redirect_url: redirect_url }
    end

    def to_json(*) = JSON.generate(fields)

    def pretty_json = JSON.pretty_generate(fields)

    # The organization's page of Apps, where GitHub sends the browser back.
    def redirect_url = "https://github.com/organizations/#{org}/settings/apps"

    # The address the page's form posts the manifest to.
    def form_action(state) = "#{redirect_url}/new?state=#{URI.encode_uri_component(state)}"
  end
end
