# frozen_string_literal: true

module RepoSetup
  # What the setup does about the protection rules that hold a job that names
  # an environment: required reviewers and a wait timer. A RestrictedEnvironment
  # takes one of these.
  module RunHolds
    # Leaves them as a person set them.
    module Kept
      # What `environment`, GitHub's answer for the environment `name`, needs
      # changed: each change in words, with the fields that make it.
      def self.changes(_environment, _name) = {}

      # What the report says of the environment `name` when nothing needs
      # changing.
      def self.settled(name) = "only the refs that match its deployment rules may use the environment #{name}"
    end

    # Removes them, so that no run waits.
    module Removed
      class << self
        # As Kept.changes.
        def changes(environment, name)
          rules = environment.fetch("protection_rules", [])
          changes = {}
          changes["removed the environment #{name}'s required reviewers"] = { reviewers: [] } if rules.any? { reviewers?(_1) }
          changes["turned off the environment #{name}'s wait timer"] = { wait_timer: 0 } if rules.any? { waits?(_1) }
          changes
        end

        # As Kept.settled.
        def settled(name)
          "the environment #{name} has no required reviewer and no wait timer, and only the refs that match its " \
            "deployment rules may use it"
        end

        private

        def reviewers?(rule) = rule["type"] == "required_reviewers" && rule["reviewers"].to_a.any?

        def waits?(rule) = rule["type"] == "wait_timer" && rule["wait_timer"].to_i.positive?
      end
    end
  end
end
