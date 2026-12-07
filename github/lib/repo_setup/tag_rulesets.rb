# frozen_string_literal: true

require_relative "command_failed"
require_relative "release_refs"
require_relative "tag_ruleset"

module RepoSetup
  # Keeps setdef's two tag rulesets on a repository. Cutter's release workflow
  # creates every release tag but one, so anyone may create a version tag (a
  # tag that begins with v and a digit, such as v1.2.3), and no one may update
  # or delete one. A tag such as vendor-2 is not a version tag and stays free. Version 1.0.0 is the release a person makes,
  # so only the repository admin role may create, update, or delete v1.0.0.
  # A repository that holds several packages tags each one with a prefix, such
  # as ferro-url/v1.0.0, so each pattern allows any number of directories,
  # none included, before the version.
  #
  # The setup finds its two rulesets by name. It creates one that is missing
  # and replaces one that differs, and it never changes or deletes a ruleset
  # under another name; it reports another tag ruleset under "To do", since
  # GitHub applies every ruleset that targets a tag. An account that GitHub
  # won't let list the rulesets gets a "To do" line that says they weren't
  # checked, which the audit prints without calling it drift.
  class TagRulesets
    # The repository admin role, as a ruleset's bypass list names it.
    ADMIN_ROLE = [5, "RepositoryRole"].freeze
    # The two rulesets every repository gets: "Release tags" and "Release 1.0.0".
    WANTED = [
      TagRuleset.new(name: "Release tags", tags: [ReleaseRefs.tag_ref(ReleaseRefs::VERSION_TAG)],
                     rules: %w[update deletion], bypass_actors: [],
                     purpose: "no one may update or delete a version tag"),
      TagRuleset.new(name: "Release 1.0.0", tags: [ReleaseRefs.tag_ref(ReleaseRefs::FIRST_RELEASE_TAG)],
                     rules: %w[creation update deletion], bypass_actors: [ADMIN_ROLE],
                     purpose: "only the repository admin role may create, update, or delete v1.0.0")
    ].freeze
    # The place in the web interface to make a ruleset, as a `format` string with the ruleset's
    # `name` and `purpose`, for a person to follow when the call that does it fails.
    STEP = "In the repository's Settings, under Rules, Rulesets, make a tag ruleset named %<name>s under which " \
           "%<purpose>s."

    # `rerun` is the command that runs the new-repository script again.
    def initialize(name:, rerun:, github:, report:)
      @name = name
      @rerun = rerun
      @github = github
      @report = report
    end

    # `repo` is what GitHub answered for the repository: empty when a dry run
    # has not created it, in which case it has no rulesets.
    def call(repo)
      existing = repo.empty? ? [] : @github.rulesets(@name)
      return unlistable if existing.nil?

      WANTED.each { |wanted| converge(wanted, existing.find { |ruleset| ruleset["name"] == wanted.name }) }
      existing.each { |ruleset| report_other(ruleset) }
    end

    private

    def converge(wanted, found)
      return create(wanted) unless found
      return report_other_target(wanted, found) unless found["target"] == "tag"

      answer = @github.ruleset(@name, found["id"])
      return update(wanted, found["id"]) unless wanted.matches?(answer)

      @report.unchanged("the ruleset #{wanted.name.inspect} is in place: #{wanted.purpose}")
      report_unread_bypass(wanted) unless answer.key?("bypass_actors")
    end

    def create(wanted)
      guarded(wanted) { @github.create_ruleset(@name, wanted.body) }
      @report.changed("created the ruleset #{wanted.name.inspect}: #{wanted.purpose}")
    end

    def update(wanted, id)
      guarded(wanted) { @github.update_ruleset(@name, id, wanted.body) }
      @report.changed("updated the ruleset #{wanted.name.inspect}: #{wanted.purpose}")
    end

    def report_other_target(wanted, found)
      @report.todo("The ruleset #{wanted.name.inspect} targets #{found['target']}, not tags, so it was left as it is. " \
                   "Rename it in the repository's Settings, under Rules, Rulesets, then run " \
                   "#{@rerun} again.", drift: true)
    end

    # An account that may not change a ruleset doesn't see its bypass list. The
    # version-tag ruleset lists no one who may bypass it, so only the 1.0.0 ruleset's list
    # matters.
    def report_unread_bypass(wanted)
      return if wanted.bypass_actors.empty?

      @report.todo("Who may bypass the ruleset #{wanted.name.inspect} was not checked, because only an admin of the " \
                   "repository can read it.", audit: true)
    end

    def report_other(ruleset)
      return if ruleset["target"] != "tag" || WANTED.any? { |wanted| wanted.name == ruleset["name"] }

      @report.todo("The tag ruleset #{ruleset['name'].inspect} isn't one new_repo_setup.rb makes, so it was left as " \
                   "it is. GitHub applies its rules to tags too: check that Cutter's release workflow may still create " \
                   "version tags under it.", audit: true)
    end

    def unlistable
      @report.todo("The tag rulesets were not checked, because GitHub did not let this account list the " \
                   "repository's rulesets.", audit: true)
    end

    def guarded(wanted)
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: " \
                           "#{format(STEP, name: wanted.name.inspect, purpose: wanted.purpose)}"
    end
  end
end
