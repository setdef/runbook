# frozen_string_literal: true

require_relative "command_failed"
require_relative "release_line"

module RepoSetup
  # The stable branch of a repository from 1.0.0 on: a branch at the commit of
  # the newest release tag, so that the repository's front page shows the
  # release people install. It creates the branch when it is missing and moves
  # it forward, never back or sideways, when it is behind. A branch that has
  # diverged from the release, as after a release branch, is left as it is and
  # reported. Safe to run again: a branch that is already right is not touched.
  class StableBranch
    # The branch's name.
    BRANCH = ReleaseLine::STABLE
    # What to run by hand when GitHub refuses the change: a push from a clone
    # that has the tag, which Git refuses too unless it is a fast-forward.
    PUSH_STEP = "in a clone that has the tag, run git push origin '%<tag>s^{commit}:refs/heads/#{BRANCH}'"

    def initialize(name:, release_line:, github:, report:)
      @name = name
      @release_line = release_line
      @github = github
      @report = report
    end

    # Brings the branch to the newest release tag. True when the branch exists
    # afterward (or would, in a dry run), false before 1.0.0, when it isn't
    # wanted.
    def call
      tag = @release_line.newest_release_tag
      return false unless tag

      sha = @github.tag_commit(@name, tag)
      @github.branch?(@name, BRANCH) ? bring_forward(tag, sha) : create(tag, sha)
      true
    end

    private

    def create(tag, sha)
      guarded(tag) { @github.create_branch(@name, BRANCH, sha) }
      @report.changed("created the #{BRANCH} branch at #{tag} (#{sha})")
    end

    def bring_forward(tag, sha)
      case @github.comparison(@name, "refs/heads/#{BRANCH}", sha)
      when "identical" then @report.unchanged("the #{BRANCH} branch is at #{tag}")
      when "behind" then @report.unchanged("the #{BRANCH} branch has the commit of #{tag}")
      when "ahead" then move_forward(tag, sha)
      else report_divergence(tag)
      end
    end

    def move_forward(tag, sha)
      guarded(tag) { @github.fast_forward_branch(@name, BRANCH, sha) }
      @report.changed("moved the #{BRANCH} branch forward to #{tag} (#{sha})")
    end

    def report_divergence(tag)
      @report.todo("The #{BRANCH} branch and #{tag} each have commits the other lacks, so the #{BRANCH} branch was " \
                   "not moved. Check by hand whether #{BRANCH} should be at #{tag}. If it should, force it there " \
                   "from a clone that has the tag: git push --force origin '#{tag}^{commit}:refs/heads/#{BRANCH}'",
                   drift: true)
    end

    def guarded(tag)
      yield
    rescue CommandFailed => error
      raise CommandFailed, "#{error.message}\nDo this by hand: #{format(PUSH_STEP, tag: tag)}"
    end
  end
end
