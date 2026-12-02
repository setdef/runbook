# frozen_string_literal: true

module RepoSetup
  # One tag ruleset as setdef wants it on every repository: its name, the tag
  # patterns it targets, the rules it enforces, who may bypass it, and what it
  # does, in words for the report. The setup finds the ruleset on GitHub by
  # its name.
  TagRuleset = Data.define(:name, :tags, :rules, :bypass_actors, :purpose) do
    # The body that creates or replaces the ruleset on GitHub.
    def body
      { name: name, target: "tag", enforcement: "active",
        conditions: { ref_name: { include: tags, exclude: [] } },
        rules: rules.map { |type| { type: type } },
        bypass_actors: bypass_actors.map { |id, type| { actor_id: id, actor_type: type, bypass_mode: "always" } } }
    end

    # Whether `answer`, what GitHub answered for a tag ruleset, enforces this
    # ruleset's rules on its tags. Rules are compared by type, and a missing
    # bypass list, which GitHub leaves out for an account that may not change
    # the ruleset, is taken to be right.
    def matches?(answer)
      ref_name = answer.dig("conditions", "ref_name") || {}
      answer["enforcement"] == "active" &&
        ref_name["include"].to_a.sort == tags.sort && ref_name["exclude"].to_a.empty? &&
        answer["rules"].to_a.map { |rule| rule["type"] }.sort == rules.sort &&
        (!answer.key?("bypass_actors") || bypass(answer["bypass_actors"]) == bypass(body[:bypass_actors]))
    end

    private

    # Each actor as its id, type, and mode, which GitHub takes to be "always"
    # when it is missing.
    def bypass(actors)
      actors.map { |actor| actor.transform_keys(&:to_s) }
            .map { |actor| [actor["actor_id"], actor["actor_type"], actor.fetch("bypass_mode", "always")] }.sort
    end
  end
end
