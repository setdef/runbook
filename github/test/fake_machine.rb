# frozen_string_literal: true

require "json"
require "fileutils"

# GitHub and Git, in memory. It is the runner port: `call(argv, write:)`
# returns a RepoSetup::CommandResult, answering the `gh` and `git` commands the
# setup runs. `commands` lists every argument array it received, `writes` the
# ones sent with write: true, and `inputs` each command that got input, with
# what it read.
class FakeMachine
  attr_reader :commands, :writes, :inputs, :repositories, :remotes
  attr_accessor :user

  ROLE_NAMES = { "pull" => "read", "push" => "write" }.freeze
  # What this fake keeps about a repository that GitHub's answer for it leaves out.
  HIDDEN = %w[branches branch_shas tag_shas parents tags issue_creation_policy private_vulnerability_reporting
              immutable_releases rulesets collaborators invitations variables environments pages deploy_keys].freeze
  # An organization that allows deploy keys or not, as GitHub shows it to the
  # signed-in account; nil when GitHub leaves the setting out.
  attr_reader :deploy_keys_settings
  # The parts of a ruleset that GitHub's list of rulesets leaves out.
  RULESET_DETAILS = %w[conditions rules bypass_actors].freeze

  # `user` is the account `gh` is signed in as. A repository it creates makes
  # it the repository's admin, as on GitHub.
  def initialize(gh: ["gh"], user: "a-person")
    @gh = gh
    @user = user
    @outsiders = []
    @people = []
    @forum_categories = []
    @commands = []
    @writes = []
    @inputs = []
    @op_secrets = {}
    @deploy_keys_settings = {}
    @owned_organizations = []
    @installations = {}
    @hidden_installations = []
    @repositories = {}
    @remotes = {}
    @local_branches = {}
    @committed = []
    @interaction_limits = {}
    @remote_trunks = []
    @failures = {}
    @next_id = 0
  end

  def with_repository(slug, **overrides)
    @repositories[slug] = new_repository(slug, "private" => false, "description" => nil).merge(overrides)
    self
  end

  # Whether GitHub shows the organization `org` as allowing deploy keys: true,
  # false, or nil when it leaves the setting out of its answer, as it does for
  # an organization that this hasn't heard of.
  def with_deploy_keys_setting(org, allowed)
    @deploy_keys_settings[org] = allowed
    self
  end

  # Makes the signed-in account an owner of the organization `org`.
  def with_organization_owned(org)
    @owned_organizations << org
    self
  end

  # A deploy key of the repository, titled `title`.
  def with_deploy_key(slug, title, read_only: false)
    @repositories.fetch(slug)["deploy_keys"] << { "title" => title, "read_only" => read_only }
    self
  end

  # The repository's tags, as GitHub lists them.
  def with_tags(slug, *names)
    @repositories.fetch(slug)["tags"].concat(names)
    self
  end

  # `role_name` is what GitHub reports: read, triage, write, maintain, or admin.
  def with_collaborator(slug, login, role_name)
    @repositories.fetch(slug)["collaborators"][login] = role_name
    self
  end

  # A personal account, which owns its repositories itself. Every other
  # account that owns a repository is an organization.
  def with_personal_account(login)
    @people << login
    self
  end

  # Someone outside the organization: adding them sends an invitation.
  def with_outsider(login)
    @outsiders << login
    self
  end

  # The forum answers 200 for this category's show.json, and 404 for any other.
  def with_forum_category(forum_url, slug)
    @forum_categories << "#{forum_url}/c/#{slug}/show.json"
    self
  end

  # An interaction limit on the repository `slug`, as GitHub answers for one,
  # that ends `days_left` days from now. An `origin` of "organization" or
  # "user" is the owner's limit, which covers the repository.
  def with_interaction_limit(slug, limit: "collaborators_only", days_left: 180, origin: "repository")
    expires_at = (Time.now.utc + (days_left * 86_400)).strftime("%Y-%m-%dT%H:%M:%SZ")
    @interaction_limits[slug] = { "limit" => limit, "origin" => origin, "expires_at" => expires_at }
    self
  end

  def interaction_limit(slug) = @interaction_limits[slug]

  def with_remote(path, url)
    @remotes[path] = url
    self
  end

  # The branch a local folder is on. A folder this has not heard of is on trunk.
  def with_local_branch(path, name)
    @local_branches[path] = name
    self
  end

  # A local folder that has a commit on trunk. A folder this has not heard of has none.
  def with_commit(path)
    @committed << path
    self
  end

  # A local folder with a local branch named trunk, which is what a commit on
  # trunk means to this fake.
  alias with_local_trunk with_commit

  # A local folder whose clone has the remote-tracking branch origin/trunk.
  def with_remote_trunk(path)
    @remote_trunks << path
    self
  end

  # Makes the next command whose arguments start with `prefix` fail with `message`.
  def fail_with(prefix, message)
    @failures[prefix] = message
  end

  # `input`, when given, is read as the command would read it, and kept in
  # `inputs` with the command's arguments.
  def call(argv, write: false, input: nil)
    @commands << argv
    @writes << argv if write
    read = input&.read
    @inputs << [argv, read] if input
    prefix, message = @failures.find { |p, _| argv.first(p.size) == p }
    return failed(message) if prefix

    return curl(argv.last) if argv.first == "curl"
    return op_read(argv.last) if argv.first(2) == %w[op read]
    return set_secret(argv.drop(@gh.size + 2), read) if argv.drop(@gh.size).first(2) == %w[secret set]

    argv.first(@gh.size) == @gh ? gh(argv.drop(@gh.size)) : git(argv.drop(1))
  end

  # A ruleset of the repository, as GitHub answers for one: id, name, target,
  # enforcement, conditions, rules, and bypass_actors.
  def with_ruleset(slug, ruleset)
    @repositories.fetch(slug)["rulesets"] << { "id" => @next_id += 1 }.merge(ruleset)
    self
  end

  # An environment of the repository: `reviewers`, the logins of its required
  # reviewers; `wait_timer`, in minutes; `policy`, its deployment branch
  # policy as GitHub gives it (nil lets every ref use it); and `rules`, its
  # deployment rules, each a name pattern and a type, "branch" or "tag".
  def with_environment(slug, name, reviewers: [], wait_timer: 0, policy: nil, rules: [], secrets: {})
    @repositories.fetch(slug)["environments"][name] =
      { "reviewers" => reviewers, "wait_timer" => wait_timer, "policy" => policy, "rules" => rules.dup,
        "secrets" => secrets.dup }
    self
  end

  # The repository's GitHub Pages site, as GitHub answers for one: `build_type`
  # is "legacy" for a site that GitHub builds from `branch`, and "workflow" for
  # one that a GitHub Actions workflow builds.
  def with_pages_site(slug, build_type:, branch: "gh-pages")
    @repositories.fetch(slug)["pages"] = { "build_type" => build_type, "source" => { "branch" => branch, "path" => "/" } }
    self
  end

  # A GitHub App installed in `org`, with the installation `id`, on every
  # repository (`selection` "all") or on `repositories`, full names. With
  # `repositories` nil, GitHub refuses to list them (403).
  def with_app_installation(org, app_id, id: 7, selection: "selected", repositories: [])
    (@installations[org] ||= []) << { "id" => id, "app_id" => app_id, "repository_selection" => selection,
                                      "html_url" => "https://github.com/organizations/#{org}/settings/installations/#{id}",
                                      "repositories" => repositories }
    self
  end

  # GitHub lists the Apps installed in `org` only to an owner: 404 to anyone else.
  def with_installations_hidden(org)
    @hidden_installations << org
    self
  end

  # The value `op read REFERENCE` gives for a 1Password secret reference.
  def with_op_secret(reference, value)
    @op_secrets[reference] = value
    self
  end

  # A branch of the repository, at the commit `at`, or at the commit of the tag
  # `at_tag`. The first branch becomes the default branch, as on GitHub.
  def branch(slug, name, at: nil, at_tag: nil)
    repo = @repositories.fetch(slug)
    repo["branches"] << name
    repo["branch_shas"][name] = at || (at_tag && tag_sha(at_tag))
    repo["default_branch"] = name if repo["branches"].size == 1
  end

  # The commit a tag points at: `sha` for a tag set by with_tag_at, and a
  # commit of its own, "commit-of-NAME", for any other.
  def tag_sha(name, repo = nil) = repo ? repo["tag_shas"].fetch(name, "commit-of-#{name}") : "commit-of-#{name}"

  # The tag NAME, on the commit `sha`.
  def with_tag_at(slug, name, sha)
    with_tags(slug, name)
    @repositories.fetch(slug)["tag_shas"][name] = sha
    self
  end

  # Each commit and its parent: `with_parents(slug, "c2" => "c1")` makes c1 the
  # parent of c2. A commit with no parent listed has none.
  def with_parents(slug, parents)
    @repositories.fetch(slug)["parents"].merge!(parents)
    self
  end

  private

  def new_repository(slug, extra)
    { "full_name" => slug, "owner" => account(slug.split("/").first), "node_id" => "R_#{@next_id += 1}", "default_branch" => "main", "has_wiki" => true,
      "has_projects" => true, "has_pull_requests" => true, "has_discussions" => false, "has_issues" => true,
      "issue_creation_policy" => "ALL", "private_vulnerability_reporting" => false, "immutable_releases" => false,
      "permissions" => { "admin" => true }, "branches" => [], "branch_shas" => {}, "tag_shas" => {}, "parents" => {},
      "tags" => [], "rulesets" => [], "collaborators" => {}, "invitations" => {}, "variables" => {},
      "environments" => {}, "pages" => nil, "deploy_keys" => [] }.merge(extra)
  end

  def gh(args)
    case args
    in ["api", "user", "--jq", ".login"] then done("#{@user}\n")
    in ["api", "--paginate", %r{\Arepos/(.+)/keys\?per_page=100\z}, "--jq", ".[] | select(.read_only | not) | .title | @json"]
      list_writable_keys(Regexp.last_match(1))
    in ["api", %r{\Aorgs/([^/]+)\z}] then show_organization(Regexp.last_match(1))
    in ["api", "-X", "PATCH", %r{\Aorgs/([^/]+)\z}, *fields] then patch_organization(Regexp.last_match(1), fields_hash(fields))
    in ["api", %r{\Auser/memberships/orgs/([^/]+)\z}] then show_membership(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/interaction-limits\z}] then show_interaction_limit(Regexp.last_match(1))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/interaction-limits\z}, *fields]
      put_interaction_limit(Regexp.last_match(1), fields_hash(fields))
    in ["api", %r{\Ausers/([^/]+)\z}, "--jq", ".type"] then done("#{account(Regexp.last_match(1))['type']}\n")
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/collaborators/([^/]+)\z}, *fields]
      put_collaborator(Regexp.last_match(1), Regexp.last_match(2), fields_hash(fields).fetch("permission", "push"))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/private-vulnerability-reporting\z}]
      enable_private_vulnerability_reporting(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/private-vulnerability-reporting\z}]
      show_private_vulnerability_reporting(Regexp.last_match(1))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/immutable-releases\z}] then enable_immutable_releases(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/immutable-releases\z}] then show_immutable_releases(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/rulesets\?includes_parents=false&per_page=100\z}] then list_rulesets(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/rulesets/(\d+)\z}] then show_ruleset(Regexp.last_match(1), Regexp.last_match(2).to_i)
    in ["api", "-X", "POST", %r{\Arepos/(.+)/rulesets\z}, *fields] then create_ruleset(Regexp.last_match(1), fields_hash(fields))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/rulesets/(\d+)\z}, *fields]
      update_ruleset(Regexp.last_match(1), Regexp.last_match(2).to_i, fields_hash(fields))
    in ["api", %r{\Arepos/(.+)/pages\z}] then show_pages_site(Regexp.last_match(1))
    in ["api", "-X", "POST", %r{\Arepos/(.+)/pages\z}, *fields] then create_pages_site(Regexp.last_match(1), fields_hash(fields))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/pages\z}, *fields] then update_pages_site(Regexp.last_match(1), fields_hash(fields))
    in ["api", %r{\Arepos/(.+)/invitations\?per_page=100\z}] then list_invitations(Regexp.last_match(1))
    in ["api", %r{\Aorgs/([^/]+)/installations\?per_page=100\z}] then list_installations(Regexp.last_match(1))
    in ["api", "--paginate", %r{\Auser/installations/(\d+)/repositories\?per_page=100\z}, "--jq", ".repositories[].full_name"]
      list_installation_repositories(Regexp.last_match(1).to_i)
    in ["api", %r{\Arepos/(.+)/actions/variables/([^/]+)\z}] then show_variable(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)/environments/([^/]+)/deployment-branch-policies\?per_page=100\z}]
      list_deployment_rules(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", "-X", "POST", %r{\Arepos/(.+)/environments/([^/]+)/deployment-branch-policies\z}, *fields]
      create_deployment_rule(Regexp.last_match(1), Regexp.last_match(2), fields_hash(fields))
    in ["api", %r{\Arepos/(.+)/environments/([^/]+)/secrets/([^/]+)\z}]
      show_secret(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
    in ["api", %r{\Arepos/(.+)/environments/([^/]+)\z}] then show_environment(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/environments/([^/]+)\z}, *fields]
      put_environment(Regexp.last_match(1), Regexp.last_match(2), fields_hash(fields))
    in ["api", "-X", "POST", %r{\Arepos/(.+)/actions/variables\z}, *fields]
      set_variable(Regexp.last_match(1), fields_hash(fields))
    in ["api", "-X", "PATCH", %r{\Arepos/(.+)/actions/variables/([^/]+)\z}, *fields]
      set_variable(Regexp.last_match(1), fields_hash(fields).merge("name" => Regexp.last_match(2)))
    in ["api", %r{\Arepos/(.+)/collaborators/([^/]+)/permission\z}]
      show_permission(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)/collaborators\?affiliation=direct&per_page=100\z}]
      list_collaborators(Regexp.last_match(1))
    in ["repo", "create", slug, *flags] then create(slug, flags)
    in ["api", "graphql", *fields] then graphql(fields_hash(fields))
    in ["api", "-X", "POST", %r{\Arepos/(.+)/git/refs\z}, *fields] then create_ref(Regexp.last_match(1), fields_hash(fields))
    in ["api", "-X", "PATCH", %r{\Arepos/(.+)/git/refs/heads/(.+)\z}, *fields]
      move_ref(Regexp.last_match(1), Regexp.last_match(2), fields_hash(fields))
    in ["api", %r{\Arepos/(.+)/commits/refs/tags/(.+)\z}, "--jq", ".sha"] then show_tag_commit(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)/compare/(.+)\.\.\.(.+)\z}, "--jq", ".status"]
      compare(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
    in ["api", "-X", "PATCH", %r{\Arepos/(.+)\z}, *fields] then patch(Regexp.last_match(1), fields_hash(fields))
    in ["api", "--paginate", %r{\Arepos/(.+)/tags\?per_page=100\z}, "--jq", ".[].name"]
      list_tags(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/branches/(.+)\z}] then show_branch(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)\z}] then show(Regexp.last_match(1))
    else failed("unexpected gh #{args.inspect}")
    end
  end

  # GitHub answers 404 to an account that isn't an admin of the repository.
  def list_writable_keys(slug)
    repo = @repositories[slug]
    return not_found unless repo&.dig("permissions", "admin")

    done(repo["deploy_keys"].reject { _1["read_only"] }.map { "#{JSON.generate(_1['title'])}\n" }.join)
  end

  def show_organization(org)
    answer = { "login" => org }
    answer["deploy_keys_enabled_for_repositories"] = @deploy_keys_settings[org] unless @deploy_keys_settings[org].nil?
    done(JSON.generate(answer))
  end

  # Only an owner may change the organization.
  def patch_organization(org, body)
    return failed("gh: Forbidden (HTTP 403)") unless @owned_organizations.include?(org)

    @deploy_keys_settings[org] = body.fetch("deploy_keys_enabled_for_repositories")
    show_organization(org)
  end

  def show_membership(org)
    done(JSON.generate(state: "active", role: @owned_organizations.include?(org) ? "admin" : "member"))
  end

  def create(slug, flags)
    return failed("name already exists on this account") if @repositories.key?(slug)

    private_repo = flags.include?("--private")
    description = flags.each_cons(2).find { |a, _| a == "--description" }&.last
    @repositories[slug] = new_repository(slug, "private" => private_repo, "description" => description)
    @repositories[slug]["collaborators"][@user] = "admin"
    done("https://github.com/#{slug}\n")
  end

  # An account as GitHub gives it in a repository's `owner`.
  def account(login) = { "login" => login, "type" => @people.include?(login) ? "User" : "Organization" }

  def show(slug)
    repo = @repositories[slug]
    repo ? done(JSON.generate(repo.except(*HIDDEN))) : not_found
  end

  # An empty object when there is no limit.
  def show_interaction_limit(slug)
    return not_found unless @repositories.key?(slug)

    done(JSON.generate(@interaction_limits.fetch(slug, {})))
  end

  # GitHub answers 409 when the owner's limit covers the repository.
  def put_interaction_limit(slug, body)
    return not_found unless @repositories.key?(slug)
    return failed("gh: Conflict (HTTP 409)") if @interaction_limits.dig(slug, "origin").to_s.match?(/organization|user/)
    return failed("unexpected expiry #{body['expiry']}") unless body["expiry"] == "six_months"

    with_interaction_limit(slug, limit: body.fetch("limit"), days_left: 183)
    done(JSON.generate(@interaction_limits[slug]))
  end

  def curl(url) = done(@forum_categories.include?(url) ? "200" : "404")

  # GitHub's default permission is push, the one role a personal account's
  # repository gives a collaborator.
  def put_collaborator(slug, login, permission)
    return not_found unless @repositories.key?(slug)

    invited = @outsiders.include?(login)
    role = ROLE_NAMES.fetch(permission, permission)
    @repositories[slug][invited ? "invitations" : "collaborators"][login] = role
    invited ? done(JSON.generate(id: 1, invitee: { login: login })) : done("")
  end

  def show_permission(slug, login)
    return not_found unless @repositories.key?(slug)

    role = @repositories[slug]["collaborators"].fetch(login, "none")
    done(JSON.generate(permission: role == "none" ? "none" : "write", role_name: role, user: { login: login }))
  end

  def list_invitations(slug)
    return not_found unless @repositories.key?(slug)

    done(JSON.generate(@repositories[slug]["invitations"].map { |login, role| { invitee: { login: login }, permissions: role } }))
  end

  def list_collaborators(slug)
    return not_found unless @repositories.key?(slug)

    done(JSON.generate(@repositories[slug]["collaborators"].map { |login, role| { login: login, role_name: role } }))
  end

  # A repository variable, as GitHub answers for one, or 404 when there is none.
  def show_variable(slug, name)
    value = @repositories[slug]&.fetch("variables")&.fetch(name, nil)
    value ? done(JSON.generate(name: name, value: value)) : not_found
  end

  def set_variable(slug, body)
    return not_found unless @repositories.key?(slug)

    @repositories[slug]["variables"][body.fetch("name")] = body.fetch("value")
    done("")
  end

  def environment(slug, name) = @repositories[slug]&.fetch("environments")&.fetch(name, nil)

  # An environment as GitHub answers for one: its protection rules, and its
  # deployment branch policy.
  def show_environment(slug, name)
    env = environment(slug, name)
    return not_found unless env

    rules = []
    rules << { "type" => "required_reviewers", "reviewers" => env["reviewers"].map { |login| { "type" => "User", "reviewer" => { "login" => login } } } } if env["reviewers"].any?
    rules << { "type" => "wait_timer", "wait_timer" => env["wait_timer"] } if env["wait_timer"].positive?
    rules << { "type" => "branch_policy" } if env["policy"]
    done(JSON.generate(name: name, protection_rules: rules, deployment_branch_policy: env["policy"]))
  end

  # Creates the environment, or changes what the body names, as GitHub's PUT does.
  def put_environment(slug, name, body)
    return not_found unless @repositories.key?(slug)

    env = (@repositories[slug]["environments"][name] ||=
             { "reviewers" => [], "wait_timer" => 0, "policy" => nil, "rules" => [], "secrets" => {} })
    env["reviewers"] = [] if body.key?("reviewers")
    env["wait_timer"] = body["wait_timer"] if body.key?("wait_timer")
    env["policy"] = body["deployment_branch_policy"] if body.key?("deployment_branch_policy")
    done(JSON.generate(name: name))
  end

  # An environment secret: its name and dates, never its value, or 404.
  def show_secret(slug, name, secret)
    environment(slug, name)&.fetch("secrets")&.key?(secret) ? done(JSON.generate(name: secret)) : not_found
  end

  # `gh secret set NAME --env ENVIRONMENT --repo ORG/NAME`, with the value on
  # standard input. gh fails for an environment that doesn't exist.
  def set_secret(args, value)
    secret, _, name, _, slug = args
    env = environment(slug, name)
    return failed("failed to fetch public key: HTTP 404: Not Found") unless env && value

    env["secrets"][secret] = value
    done("")
  end

  def list_installations(org)
    return not_found if @hidden_installations.include?(org)

    done(JSON.generate(installations: @installations.fetch(org, []).map { |i| i.except("repositories") }))
  end

  def list_installation_repositories(id)
    installation = @installations.values.flatten.find { |i| i["id"] == id }
    return not_found unless installation
    return RepoSetup::CommandResult.new(stdout: "", stderr: "gh: Forbidden (HTTP 403)\n", success: false) unless installation["repositories"]

    done(installation["repositories"].map { |name| "#{name}\n" }.join)
  end

  def op_read(reference)
    value = @op_secrets[reference]
    value ? done(value) : failed("[ERROR] could not read secret '#{reference}': item not found")
  end

  def list_deployment_rules(slug, name)
    env = environment(slug, name)
    return not_found unless env

    policies = env["rules"].each_with_index.map { |(pattern, type), id| { id: id, name: pattern, type: type } }
    done(JSON.generate(total_count: policies.size, branch_policies: policies))
  end

  # GitHub answers 404 for an environment whose policy isn't custom rules.
  def create_deployment_rule(slug, name, body)
    env = environment(slug, name)
    return not_found unless env&.dig("policy", "custom_branch_policies")

    env["rules"] << [body.fetch("name"), body.fetch("type", "branch")]
    done(JSON.generate(name: body["name"], type: body["type"]))
  end

  def show_private_vulnerability_reporting(slug)
    return not_found unless @repositories.key?(slug)

    done(JSON.generate(enabled: @repositories[slug]["private_vulnerability_reporting"]))
  end

  def enable_private_vulnerability_reporting(slug)
    return not_found unless @repositories.key?(slug)

    @repositories[slug]["private_vulnerability_reporting"] = true
    done("")
  end

  # GitHub answers 404 both when the setting is off and when the account isn't
  # the repository's admin.
  def show_immutable_releases(slug)
    repo = @repositories[slug]
    return not_found unless repo && repo["immutable_releases"] && repo.dig("permissions", "admin")

    done(JSON.generate(enabled: true, enforced_by_owner: false))
  end

  def enable_immutable_releases(slug)
    return not_found unless @repositories.key?(slug)

    @repositories[slug]["immutable_releases"] = true
    done("")
  end

  def list_rulesets(slug)
    repo = @repositories[slug]
    return not_found unless repo

    done(JSON.generate(repo["rulesets"].map { |ruleset| ruleset.except(*RULESET_DETAILS) }))
  end

  # GitHub returns bypass_actors only to an account that may change the
  # ruleset, which this fake takes to be the repository's admin.
  def show_ruleset(slug, id)
    repo = @repositories[slug]
    ruleset = repo && repo["rulesets"].find { |r| r["id"] == id }
    return not_found unless ruleset

    done(JSON.generate(repo.dig("permissions", "admin") ? ruleset : ruleset.except("bypass_actors")))
  end

  def create_ruleset(slug, body)
    return not_found unless @repositories.key?(slug)

    with_ruleset(slug, body)
    done(JSON.generate(@repositories[slug]["rulesets"].last))
  end

  # Replaces what the body names, as GitHub's PUT does, and keeps the rest.
  def update_ruleset(slug, id, body)
    ruleset = @repositories[slug]&.fetch("rulesets")&.find { |r| r["id"] == id }
    return not_found unless ruleset

    ruleset.merge!(body)
    done(JSON.generate(ruleset))
  end

  def show_pages_site(slug)
    site = @repositories[slug]&.fetch("pages")
    site ? done(JSON.generate(site)) : not_found
  end

  # GitHub answers 409 to a repository that has a site already.
  def create_pages_site(slug, body)
    repo = @repositories[slug]
    return not_found unless repo
    return failed("gh: Conflict (HTTP 409)") if repo["pages"]

    repo["pages"] = { "build_type" => body.fetch("build_type"), "source" => { "branch" => "main", "path" => "/" } }
    done(JSON.generate(repo["pages"]))
  end

  # Changes what the body names, as GitHub's PUT does, and answers 204.
  def update_pages_site(slug, body)
    site = @repositories[slug]&.fetch("pages")
    return not_found unless site

    site.merge!(body)
    done("")
  end

  def list_tags(slug)
    return not_found unless @repositories.key?(slug)

    done(@repositories[slug]["tags"].map { |name| "#{name}\n" }.join)
  end

  def show_branch(slug, name)
    @repositories[slug]&.fetch("branches")&.include?(name) ? done("{}") : not_found
  end

  def show_tag_commit(slug, tag)
    repo = @repositories[slug]
    repo && repo["tags"].include?(tag) ? done("#{tag_sha(tag, repo)}\n") : not_found
  end

  def create_ref(slug, body)
    repo = @repositories[slug]
    return not_found unless repo

    name = body.fetch("ref").delete_prefix("refs/heads/")
    return failed("gh: Reference already exists (HTTP 422)") if repo["branches"].include?(name)

    repo["branches"] << name
    repo["branch_shas"][name] = body.fetch("sha")
    done(JSON.generate(ref: body["ref"], object: { sha: body["sha"] }))
  end

  # Moves a branch the way GitHub does: with force false, only to a commit that
  # has the branch's commit as an ancestor.
  def move_ref(slug, branch, body)
    repo = @repositories[slug]
    return not_found unless repo&.fetch("branches")&.include?(branch)

    current = repo["branch_shas"][branch]
    if body["force"] != true && !ancestors(repo, body.fetch("sha")).include?(current)
      return failed("gh: Update is not a fast forward (HTTP 422)")
    end

    repo["branch_shas"][branch] = body.fetch("sha")
    done(JSON.generate(ref: "refs/heads/#{branch}", object: { sha: body["sha"] }))
  end

  # GitHub's compare of BASE...HEAD, by commit, branch name, or refs/heads/
  # branch name: "identical", "ahead" (BASE is an ancestor of HEAD), "behind"
  # (HEAD is an ancestor of BASE), or "diverged".
  def compare(slug, base, head)
    repo = @repositories[slug]
    return not_found unless repo

    base = repo["branch_shas"].fetch(base.delete_prefix("refs/heads/"), base)
    head = repo["branch_shas"].fetch(head.delete_prefix("refs/heads/"), head)
    status = if base == head then "identical"
             elsif ancestors(repo, head).include?(base) then "ahead"
             elsif ancestors(repo, base).include?(head) then "behind"
             else "diverged"
             end
    done("#{status}\n")
  end

  # The commit and every commit behind it.
  def ancestors(repo, sha)
    seen = []
    pending = [sha]
    until pending.empty?
      current = pending.pop
      next if seen.include?(current)

      seen << current
      pending.concat(Array(repo["parents"][current]))
    end
    seen
  end

  def patch(slug, body)
    return not_found unless @repositories.key?(slug)

    @repositories[slug].merge!(body)
    done(JSON.generate(@repositories[slug]))
  end

  # What `gh api` sends for `-f key=value` (a string) and `-F key=value` (true,
  # false, null, and integers become JSON values), with `key[sub]` nesting,
  # `key[]=value` arrays, `key[]` for an empty array, and `key[][sub]=value`
  # for an array of objects. Like gh 2.106.0's `parseFields`, it reads every
  # -f field before every -F field, and a key that the last object in an array
  # already has starts the next object.
  def fields_hash(fields)
    pairs = fields.each_slice(2).to_a
    pairs.each { |flag, _| raise ArgumentError, "unexpected gh api flag #{flag}" unless %w[-f -F].include?(flag) }
    (pairs.select { |flag, _| flag == "-f" } + pairs.select { |flag, _| flag == "-F" })
      .each_with_object({}) { |(flag, pair), hash| add_field(hash, flag, pair) }
  end

  def add_field(hash, flag, pair)
    key, value = pair.split("=", 2)
    value = JSON.parse(value) if flag == "-F" && value&.match?(/\A(true|false|null|\d+)\z/)
    level, name, array = field_level(hash, [key[/\A[^\[]*/], *key.scan(/\[([^\]]*)\]/).flatten])
    return level[name] = value unless array

    value.nil? ? level[name] = [] : (level[name] ||= []) << value
  end

  # The Hash a field goes into, the key it goes under there, and whether that
  # key holds an array.
  def field_level(hash, keys)
    level = hash
    name = nil
    array = false
    keys.each do |key|
      next array = true if key.empty?

      level = array ? object_in_array(level, name, key) : (level[name] ||= {}) if name
      array = false
      name = key
    end
    [level, name, array]
  end

  def object_in_array(level, name, key)
    items = (level[name] ||= [])
    last = items.last
    return last if last.is_a?(Hash) && (!last.key?(key) || last[key].is_a?(Array))

    items << {}
    items.last
  end

  def graphql(request)
    variables = request.fetch("variables", request.except("query"))
    if request.fetch("query").start_with?("mutation")
      apply_mutation(variables.fetch("input"))
    else
      repo = @repositories["#{variables['owner']}/#{variables['name']}"]
      done(JSON.generate(data: { repository: repo && { issueCreationPolicy: repo["issue_creation_policy"] } }))
    end
  end

  def apply_mutation(input)
    repo = @repositories.values.find { |r| r["node_id"] == input.fetch("repositoryId") }
    repo["issue_creation_policy"] = input["issueCreationPolicy"] if input.key?("issueCreationPolicy")
    repo["has_discussions"] = input["hasDiscussionsEnabled"] if input.key?("hasDiscussionsEnabled")
    done(JSON.generate(data: { updateRepository: { clientMutationId: nil } }))
  end

  def git(args)
    case args
    in ["init", "-b", "trunk", path]
      FileUtils.mkdir_p(File.join(path, ".git"))
      done("Initialized empty Git repository in #{path}/.git/\n")
    in ["-C", path, "rev-parse", "--verify", "--quiet", "refs/heads/trunk"]
      @committed.include?(path) ? done("0123abc\n") : failed("")
    in ["-C", path, "rev-parse", "--verify", "--quiet", "refs/remotes/origin/trunk"]
      @remote_trunks.include?(path) ? done("0123abc\n") : failed("")
    in ["-C", path, "branch", "--show-current"] then done("#{@local_branches.fetch(path, 'trunk')}\n")
    in ["-C", path, "remote", "get-url", "origin"]
      @remotes.key?(path) ? done("#{@remotes[path]}\n") : failed("error: No such remote 'origin'")
    in ["-C", path, "remote", "add", "origin", url]
      @remotes[path] = url
      done("")
    else failed("unexpected git #{args.inspect}")
    end
  end

  def done(out) = RepoSetup::CommandResult.new(stdout: out, stderr: "", success: true)
  def failed(message) = RepoSetup::CommandResult.new(stdout: "", stderr: "#{message}\n", success: false)
  def not_found = RepoSetup::CommandResult.new(stdout: "{\"message\":\"Not Found\"}", stderr: "gh: Not Found (HTTP 404)\n", success: false)
end
