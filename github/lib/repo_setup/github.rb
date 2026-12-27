# frozen_string_literal: true

require "json"
require "shellwords"
require_relative "command_failed"

module RepoSetup
  # The GitHub calls this setup makes, through the `gh` command. `gh` is an
  # argument array, so another command that takes the same arguments can
  # stand in for it. Raises CommandFailed when a call fails, except where a
  # missing repository or branch is an answer.
  #
  # Every request sends its settings as `gh api` fields, never as a body on
  # standard input. A String goes with `-f key=value`, which sends it as is. A
  # true, false, or Integer goes with `-F key=value`, which "converts" the
  # literal values `true`, `false`, `null`, and integers "to appropriate JSON
  # types". A nested Hash goes as `key[subkey]=value`, an Array as
  # `key[]=value` for each item, and an empty Array as `key[]`. For GraphQL,
  # "all fields other than `query` and `operationName` are interpreted as
  # GraphQL variables" (https://cli.github.com/manual/gh_api, "Options" and
  # the description of `-F/--field`).
  #
  # An Array of Hashes goes as `key[][subkey]=value`, and gh starts the next
  # object when a key repeats. gh reads every `-f` field before every `-F`
  # field (`parseFields` in gh's pkg/cmd/api/fields.go), so an Array may hold
  # only one Hash that mixes Strings with other values.
  class Github
    # The GraphQL mutation `update_settings` sends.
    UPDATE_REPOSITORY = "mutation($input: UpdateRepositoryInput!) { updateRepository(input: $input) { clientMutationId } }"
    # The GraphQL query `issue_creation_policy` sends.
    READ_POLICY = "query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { issueCreationPolicy } }"

    # The interaction limit that lets only collaborators comment, open issues,
    # and create pull requests, for the longest time GitHub takes.
    COLLABORATORS_LIMIT = { limit: "collaborators_only", expiry: "six_months" }.freeze

    def initialize(runner:, gh: ["gh"])
      @runner = runner
      @gh = gh
    end

    # GET /repos/ORG/NAME/keys: the titles of the repository's deploy keys that
    # may write, all pages. Nil when GitHub answers 403 or 404, as it does to
    # an account that isn't an admin of the repository. Each title is read as
    # JSON, since a title may hold a line break.
    def writable_deploy_key_titles(name)
      result = run(["api", "--paginate", "repos/#{name}/keys?per_page=100", "--jq",
                    ".[] | select(.read_only | not) | .title | @json"], missing_ok: true, forbidden_ok: true)
      result && result.stdout.lines.map { |line| JSON.parse(line) }
    end

    # GET /orgs/ORG: `deploy_keys_enabled_for_repositories`, whether deploy
    # keys may be added and used for the organization's repositories. Nil when
    # GitHub leaves it out, as it may for an account that isn't an owner with
    # the scope admin:org, or answers 403 or 404.
    def deploy_keys_allowed?(org)
      result = run(["api", "orgs/#{org}"], missing_ok: true, forbidden_ok: true)
      result && JSON.parse(result.stdout)["deploy_keys_enabled_for_repositories"]
    end

    # GET /user/memberships/orgs/ORG: whether the signed-in account is an
    # owner of the organization, the role GitHub calls "admin".
    def organization_owner?(org)
      result = run(["api", "user/memberships/orgs/#{org}"], missing_ok: true, forbidden_ok: true)
      !result.nil? && JSON.parse(result.stdout).values_at("state", "role") == %w[active admin]
    end

    # PATCH /orgs/ORG, which only an owner may send.
    def allow_deploy_keys(org)
      run(allow_deploy_keys_args(org), write: true)
    end

    # The command a person types to do what allow_deploy_keys does.
    def allow_deploy_keys_command(org) = Shellwords.join([*@gh, *allow_deploy_keys_args(org)])

    # The command that adds the scope admin:org to gh's sign-in. Without it,
    # GitHub doesn't show an owner an organization's full details.
    def organization_scope_command
      Shellwords.join([*@gh, "auth", "refresh", "-h", "github.com", "-s", "admin:org"])
    end

    # The login of the account `gh` is signed in as.
    def signed_in_login
      run(["api", "user", "--jq", ".login"]).stdout.strip
    end

    # GET /repos/ORG/NAME/collaborators/LOGIN/permission: the role GitHub
    # reports (read, triage, write, maintain, admin, or a custom role's
    # name), or "none". An empty `role_name` counts as "none".
    def collaborator_role(name, login)
      result = run(["api", "repos/#{name}/collaborators/#{login}/permission"], missing_ok: true)
      role = result && JSON.parse(result.stdout)["role_name"]
      role.to_s.empty? ? "none" : role
    end

    # The people with a role granted on the repository itself, as login => role.
    # One page of up to 100.
    def direct_collaborators(name)
      result = run(["api", "repos/#{name}/collaborators?affiliation=direct&per_page=100"], missing_ok: true)
      return {} unless result

      JSON.parse(result.stdout).to_h { |person| [person["login"], person["role_name"]] }
    end

    # GET /repos/ORG/NAME/invitations: the open invitations, as login => role
    # (read, triage, write, maintain, admin). GitHub lists them only for an
    # account with admin rights, so an answer of "forbidden" or "not found"
    # is read as no invitations. One page of up to 100.
    def pending_invitations(name)
      result = run(["api", "repos/#{name}/invitations?per_page=100"], missing_ok: true, forbidden_ok: true)
      return {} unless result

      JSON.parse(result.stdout).to_h { |invitation| [invitation.dig("invitee", "login"), invitation["permissions"]] }
    end

    # PUT /repos/ORG/NAME/collaborators/LOGIN. True when GitHub answers with an
    # invitation (201), false when it adds or changes the role at once (204).
    # GitHub's page says `permission` is "Only valid on organization-owned
    # repositories", so a `role` of nil sends none, and GitHub gives its
    # default, push.
    def set_collaborator_role(name, login, role)
      permission = role ? fields(permission: role) : []
      result = run(["api", "-X", "PUT", "repos/#{name}/collaborators/#{login}", *permission], write: true)
      !result.stdout.strip.empty?
    end

    # GET /users/LOGIN: "User" for a personal account, "Organization" for an
    # organization, or nil when there is no such account.
    def account_type(login)
      result = run(["api", "users/#{login}", "--jq", ".type"], missing_ok: true)
      result&.stdout&.strip
    end

    # GET /repos/ORG/NAME as a Hash, or nil when there is no such repository.
    def repository(name)
      result = run(["api", "repos/#{name}"], missing_ok: true)
      result && JSON.parse(result.stdout)
    end

    def create_repository(name, visibility:, description:)
      argv = ["repo", "create", name.to_s, "--#{visibility}"]
      argv.push("--description", description) if description
      run(argv, write: true)
    end

    # PATCH /repos/ORG/NAME with the settings in `body`.
    def update_repository(name, body)
      run(["api", "-X", "PATCH", "repos/#{name}", *fields(body)], write: true)
    end

    # GET /repos/ORG/NAME/private-vulnerability-reporting: true or false, or
    # nil when GitHub refuses the account the answer (403).
    def private_vulnerability_reporting?(name)
      result = run(["api", "repos/#{name}/private-vulnerability-reporting"], forbidden_ok: true)
      result && JSON.parse(result.stdout)["enabled"]
    end

    # PUT /repos/ORG/NAME/private-vulnerability-reporting, which needs admin
    # rights on the repository. GitHub answers 204.
    def enable_private_vulnerability_reporting(name)
      run(["api", "-X", "PUT", "repos/#{name}/private-vulnerability-reporting"], write: true)
    end

    # GET /repos/ORG/NAME/immutable-releases: true when GitHub answers 200 with
    # `enabled`, false when it answers 404, and nil when it answers 403.
    # GitHub answers 404 to an account that isn't an admin of the repository
    # whatever the setting is, so only an admin's false means off.
    def immutable_releases?(name)
      result = run(["api", "repos/#{name}/immutable-releases"], missing_ok: true, missing: false, forbidden_ok: true)
      result && JSON.parse(result.stdout)["enabled"]
    end

    # PUT /repos/ORG/NAME/immutable-releases, which needs admin rights on the
    # repository. GitHub answers 204.
    def enable_immutable_releases(name)
      run(["api", "-X", "PUT", "repos/#{name}/immutable-releases"], write: true)
    end

    # GET /repos/ORG/NAME/pages: the repository's GitHub Pages site, with its
    # `build_type` ("legacy" when GitHub builds it from a branch, "workflow"
    # when a GitHub Actions workflow builds it) and `source`. Nil when GitHub
    # answers 404, as it does for a repository with no site.
    def pages_site(name)
      result = run(["api", "repos/#{name}/pages"], missing_ok: true)
      result && JSON.parse(result.stdout)
    end

    # POST /repos/ORG/NAME/pages with the build type "workflow". This and the
    # PUT need an administrator or maintainer of the repository, or the
    # "manage GitHub Pages settings" permission.
    def create_pages_site(name)
      run(["api", "-X", "POST", "repos/#{name}/pages", *fields(build_type: "workflow")], write: true)
    end

    # PUT /repos/ORG/NAME/pages with the build type "workflow". GitHub answers 204.
    def update_pages_build_type(name)
      run(["api", "-X", "PUT", "repos/#{name}/pages", *fields(build_type: "workflow")], write: true)
    end

    # The repository's own rulesets, without the ones it gets from its
    # organization: id, name, target, and enforcement, but not the rules,
    # conditions, or bypass list, which only `ruleset` returns. One page of
    # up to 100; GitHub allows 75 rulesets on a repository. Nil when GitHub
    # answers 404.
    def rulesets(name)
      result = run(["api", "repos/#{name}/rulesets?includes_parents=false&per_page=100"], missing_ok: true)
      result && JSON.parse(result.stdout)
    end

    # GET /repos/ORG/NAME/rulesets/ID. GitHub leaves out `bypass_actors` for
    # an account that may not change the ruleset.
    def ruleset(name, id)
      JSON.parse(run(["api", "repos/#{name}/rulesets/#{id}"]).stdout)
    end

    # POST /repos/ORG/NAME/rulesets with the ruleset in `body`.
    def create_ruleset(name, body)
      run(["api", "-X", "POST", "repos/#{name}/rulesets", *fields(body)], write: true)
    end

    # PUT /repos/ORG/NAME/rulesets/ID with the whole ruleset in `body`.
    def update_ruleset(name, id, body)
      run(["api", "-X", "PUT", "repos/#{name}/rulesets/#{id}", *fields(body)], write: true)
    end

    # The names of the repository's tags, or none when there is no such
    # repository. All pages, which `gh api --paginate` follows.
    def tags(name)
      result = run(["api", "--paginate", "repos/#{name}/tags?per_page=100", "--jq", ".[].name"], missing_ok: true)
      result ? result.stdout.split : []
    end

    def branch?(name, branch)
      !run(["api", "repos/#{name}/branches/#{branch}"], missing_ok: true).nil?
    end

    # GET /repos/ORG/NAME/commits/refs/tags/TAG: the SHA of the commit a tag
    # points at. For an annotated tag, that is the commit the tag object points
    # at. GitHub answers 422 to the shorter form `commits/tags/TAG`.
    def tag_commit(name, tag)
      run(["api", "repos/#{name}/commits/refs/tags/#{tag}", "--jq", ".sha"]).stdout.strip
    end

    # GET /repos/ORG/NAME/compare/BASE...HEAD: "identical", "ahead" (BASE is an
    # ancestor of HEAD), "behind" (HEAD is an ancestor of BASE), or "diverged".
    def comparison(name, base, head)
      run(["api", "repos/#{name}/compare/#{base}...#{head}", "--jq", ".status"]).stdout.strip
    end

    # POST /repos/ORG/NAME/git/refs: a branch at the commit `sha`.
    def create_branch(name, branch, sha)
      run(["api", "-X", "POST", "repos/#{name}/git/refs", *fields(ref: "refs/heads/#{branch}", sha: sha)], write: true)
    end

    # PATCH /repos/ORG/NAME/git/refs/heads/BRANCH with `force` false, which
    # GitHub answers only for a move that is a fast-forward.
    def fast_forward_branch(name, branch, sha)
      run(["api", "-X", "PATCH", "repos/#{name}/git/refs/heads/#{branch}", *fields(sha: sha, force: false)],
          write: true)
    end

    # GET /repos/ORG/NAME/actions/variables/VARIABLE: the repository
    # variable's value, or nil when the repository has no such variable.
    def variable(name, variable)
      result = run(["api", "repos/#{name}/actions/variables/#{variable}"], missing_ok: true)
      result && JSON.parse(result.stdout)["value"]
    end

    # POST /repos/ORG/NAME/actions/variables: a repository variable that
    # GitHub Actions workflows read as `vars.VARIABLE`.
    def create_variable(name, variable, value)
      run(["api", "-X", "POST", "repos/#{name}/actions/variables", *fields(name: variable, value: value)], write: true)
    end

    # PATCH /repos/ORG/NAME/actions/variables/VARIABLE with a new value.
    def update_variable(name, variable, value)
      run(["api", "-X", "PATCH", "repos/#{name}/actions/variables/#{variable}", *fields(value: value)], write: true)
    end

    # GET /repos/ORG/NAME/environments/ENVIRONMENT as a Hash, or nil when
    # the repository has no such environment.
    def environment(name, environment)
      result = run(["api", "repos/#{name}/environments/#{environment}"], missing_ok: true)
      result && JSON.parse(result.stdout)
    end

    # PUT /repos/ORG/NAME/environments/ENVIRONMENT, which creates the
    # environment, or changes it, with the protection rules in `body`.
    def update_environment(name, environment, body)
      run(["api", "-X", "PUT", "repos/#{name}/environments/#{environment}", *fields(body)], write: true)
    end

    # The environment's deployment branch and tag rules, each as its name
    # pattern and its type, "branch" or "tag". None when GitHub answers 404,
    # as it does for an environment that doesn't exist. One page of up to 100.
    def deployment_rules(name, environment)
      path = "repos/#{name}/environments/#{environment}/deployment-branch-policies?per_page=100"
      result = run(["api", path], missing_ok: true)
      return [] unless result

      JSON.parse(result.stdout).fetch("branch_policies", []).map { |rule| [rule["name"], rule["type"]] }
    end

    # POST /repos/ORG/NAME/environments/ENVIRONMENT/deployment-branch-policies:
    # a rule that lets the branches or tags (`type`) that match `pattern` use
    # the environment.
    def create_deployment_rule(name, environment, pattern, type)
      run(["api", "-X", "POST", "repos/#{name}/environments/#{environment}/deployment-branch-policies",
           *fields(name: pattern, type: type)], write: true)
    end

    # GET /repos/ORG/NAME/environments/ENVIRONMENT/secrets/SECRET: whether
    # the environment has the secret. GitHub never gives a secret's value back.
    def environment_secret?(name, environment, secret)
      !run(["api", "repos/#{name}/environments/#{environment}/secrets/#{secret}"], missing_ok: true).nil?
    end

    # `gh secret set`, which encrypts the value with the repository's public
    # key before it sends it, as GitHub's API requires. The value goes on
    # standard input: `key` is read, as an IO is, only when the command runs.
    def set_environment_secret(name, environment, secret, key)
      run(["secret", "set", secret, "--env", environment, "--repo", name.to_s], write: true, input: key)
    end

    # GET /orgs/ORG/installations: the GitHub Apps installed in the
    # organization, each with its `id`, `app_id`, `repository_selection`
    # ("all" or "selected"), and `html_url`, the page that configures it.
    # GitHub lists them only to an owner of the organization; nil when it
    # answers 403 or 404. One page of up to 100.
    def app_installations(org)
      result = run(["api", "orgs/#{org}/installations?per_page=100"], missing_ok: true, forbidden_ok: true)
      result && JSON.parse(result.stdout)["installations"]
    end

    # GET /user/installations/ID/repositories: the full names, ORG/NAME, of
    # the repositories of an installation that the signed-in account may
    # see. All pages. Nil when GitHub answers 403 or 404, as it may for a
    # token that no GitHub App issued.
    def installation_repositories(id)
      result = run(["api", "--paginate", "user/installations/#{id}/repositories?per_page=100", "--jq",
                    ".repositories[].full_name"], missing_ok: true, forbidden_ok: true)
      result&.stdout&.split
    end

    # "ALL" or "COLLABORATORS_ONLY". REST does not return it.
    def issue_creation_policy(name)
      graphql(READ_POLICY, { owner: name.owner, name: name.name }).dig("data", "repository", "issueCreationPolicy")
    end

    # The GraphQL updateRepository mutation, for the settings REST can't change.
    def update_settings(repository_id, input)
      graphql(UPDATE_REPOSITORY, { input: { repositoryId: repository_id }.merge(input) }, write: true)
    end

    # GET /repos/ORG/NAME/interaction-limits: the limit that covers the
    # repository, with its `limit`, `origin` ("repository", "organization", or
    # "user"), and `expires_at`; an empty Hash when there is none; and nil
    # when GitHub refuses the account the answer (403), as it does to anyone
    # but an admin of the repository.
    def interaction_limit(name)
      result = run(["api", "repos/#{name}/interaction-limits"], forbidden_ok: true)
      return unless result

      result.stdout.strip.empty? ? {} : JSON.parse(result.stdout)
    end

    # PUT /repos/ORG/NAME/interaction-limits with COLLABORATORS_LIMIT, which
    # needs admin rights on the repository.
    def limit_interactions(name)
      run(limit_args("repos/#{name}"), write: true)
    end

    # The two commands a person types to give COLLABORATORS_LIMIT to every
    # public repository of `owner`: the first adds the scope to gh's sign-in
    # that the second, the PUT, takes. `organization` says which kind of
    # account `owner` is; for a personal account, gh must be signed in as it.
    def owner_limit_commands(owner, organization:)
      path, scope = organization ? ["orgs/#{owner}", "admin:org"] : %w[user user]
      [%w[auth refresh -h github.com -s] + [scope], limit_args(path)].map { |args| Shellwords.join([*@gh, *args]) }
    end

    private

    def allow_deploy_keys_args(org)
      ["api", "-X", "PATCH", "orgs/#{org}", *fields(deploy_keys_enabled_for_repositories: true)]
    end

    def limit_args(path)
      ["api", "-X", "PUT", "#{path}/interaction-limits", *fields(COLLABORATORS_LIMIT)]
    end

    def graphql(query, variables, write: false)
      result = run(["api", "graphql", "-f", "query=#{query}", *fields(variables)], write: write)
      answer = result.stdout.empty? ? {} : JSON.parse(result.stdout)
      raise CommandFailed, "GitHub's GraphQL API answered: #{answer['errors'].inspect}" if answer["errors"]

      answer
    end

    # `gh api` field flags for the settings in `values`, nested under `prefix`.
    def fields(values, prefix = nil)
      values.flat_map do |key, value|
        name = prefix ? "#{prefix}[#{key}]" : key.to_s
        case value
        when Hash then fields(value, name)
        when Array then array_fields(value, "#{name}[]")
        when String then ["-f", "#{name}=#{value}"]
        else ["-F", "#{name}=#{value}"]
        end
      end
    end

    def array_fields(items, name)
      return ["-f", name] if items.empty?

      items.flat_map { |item| item.is_a?(Hash) ? fields(item, name) : fields({ name => item }) }
    end

    # `missing` is what a 404 answers when `missing_ok` is set.
    def run(args, write: false, missing_ok: false, missing: nil, forbidden_ok: false, input: nil)
      argv = [*@gh, *args]
      result = @runner.call(argv, write: write, input: input)
      return result if result.success?
      return missing if missing_ok && result.stderr.include?("HTTP 404")
      return nil if forbidden_ok && result.stderr.include?("HTTP 403")

      raise CommandFailed, "#{argv.first(4).join(' ')} failed: #{result.stderr.strip}"
    end
  end
end
