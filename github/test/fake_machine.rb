# frozen_string_literal: true

require "json"
require "fileutils"

# GitHub and Git, in memory. It is the runner port: `call(argv, write:)`
# returns a RepoSetup::CommandResult, answering the `gh` and `git` commands the
# setup runs. `commands` lists every argument array it received, `writes` the
# ones sent with write: true.
class FakeMachine
  attr_reader :commands, :writes, :repositories, :remotes
  attr_accessor :user

  ROLE_NAMES = { "pull" => "read", "push" => "write" }.freeze

  # `user` is the account `gh` is signed in as. A repository it creates makes
  # it the repository's admin, as on GitHub.
  def initialize(gh: ["gh"], user: "a-person")
    @gh = gh
    @user = user
    @outsiders = []
    @forum_categories = []
    @commands = []
    @writes = []
    @repositories = {}
    @remotes = {}
    @local_branches = {}
    @committed = []
    @remote_trunks = []
    @failures = {}
    @next_id = 0
  end

  def with_repository(slug, **overrides)
    @repositories[slug] = new_repository(slug, "private" => false, "description" => nil).merge(overrides)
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

  def call(argv, write: false)
    @commands << argv
    @writes << argv if write
    prefix, message = @failures.find { |p, _| argv.first(p.size) == p }
    return failed(message) if prefix

    return curl(argv.last) if argv.first == "curl"

    argv.first(@gh.size) == @gh ? gh(argv.drop(@gh.size)) : git(argv.drop(1))
  end

  def branch(slug, name)
    @repositories.fetch(slug)["branches"] << name
    @repositories.fetch(slug)["default_branch"] = name if @repositories.fetch(slug)["branches"].size == 1
  end

  private

  def new_repository(slug, extra)
    { "full_name" => slug, "node_id" => "R_#{@next_id += 1}", "default_branch" => "main", "has_wiki" => true,
      "has_projects" => true, "has_pull_requests" => true, "has_discussions" => false, "has_issues" => true,
      "issue_creation_policy" => "ALL", "private_vulnerability_reporting" => false, "branches" => [], "tags" => [], "collaborators" => {}, "invitations" => {} }.merge(extra)
  end

  def gh(args)
    case args
    in ["api", "user", "--jq", ".login"] then done("#{@user}\n")
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/collaborators/([^/]+)\z}, *fields]
      put_collaborator(Regexp.last_match(1), Regexp.last_match(2), fields_hash(fields).fetch("permission"))
    in ["api", "-X", "PUT", %r{\Arepos/(.+)/private-vulnerability-reporting\z}]
      enable_private_vulnerability_reporting(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/private-vulnerability-reporting\z}]
      show_private_vulnerability_reporting(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/invitations\?per_page=100\z}] then list_invitations(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/collaborators/([^/]+)/permission\z}]
      show_permission(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)/collaborators\?affiliation=direct&per_page=100\z}]
      list_collaborators(Regexp.last_match(1))
    in ["repo", "create", slug, *flags] then create(slug, flags)
    in ["api", "graphql", *fields] then graphql(fields_hash(fields))
    in ["api", "-X", "PATCH", %r{\Arepos/(.+)\z}, *fields] then patch(Regexp.last_match(1), fields_hash(fields))
    in ["api", "--paginate", %r{\Arepos/(.+)/tags\?per_page=100\z}, "--jq", ".[].name"]
      list_tags(Regexp.last_match(1))
    in ["api", %r{\Arepos/(.+)/branches/(.+)\z}] then show_branch(Regexp.last_match(1), Regexp.last_match(2))
    in ["api", %r{\Arepos/(.+)\z}] then show(Regexp.last_match(1))
    else failed("unexpected gh #{args.inspect}")
    end
  end

  def create(slug, flags)
    return failed("name already exists on this account") if @repositories.key?(slug)

    private_repo = flags.include?("--private")
    description = flags.each_cons(2).find { |a, _| a == "--description" }&.last
    @repositories[slug] = new_repository(slug, "private" => private_repo, "description" => description)
    @repositories[slug]["collaborators"][@user] = "admin"
    done("https://github.com/#{slug}\n")
  end

  def show(slug)
    repo = @repositories[slug]
    repo ? done(JSON.generate(repo.except("branches", "tags", "issue_creation_policy", "private_vulnerability_reporting", "collaborators",
                                 "invitations"))) : not_found
  end

  def curl(url) = done(@forum_categories.include?(url) ? "200" : "404")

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

  def show_private_vulnerability_reporting(slug)
    return not_found unless @repositories.key?(slug)

    done(JSON.generate(enabled: @repositories[slug]["private_vulnerability_reporting"]))
  end

  def enable_private_vulnerability_reporting(slug)
    return not_found unless @repositories.key?(slug)

    @repositories[slug]["private_vulnerability_reporting"] = true
    done("")
  end

  def list_tags(slug)
    return not_found unless @repositories.key?(slug)

    done(@repositories[slug]["tags"].map { |name| "#{name}\n" }.join)
  end

  def show_branch(slug, name)
    @repositories[slug]&.fetch("branches")&.include?(name) ? done("{}") : not_found
  end

  def patch(slug, body)
    return not_found unless @repositories.key?(slug)

    @repositories[slug].merge!(body)
    done(JSON.generate(@repositories[slug]))
  end

  # What `gh api` sends for `-f key=value` (a string) and `-F key=value` (true,
  # false, null, and integers become JSON values), with `key[sub]` nesting.
  def fields_hash(fields)
    fields.each_slice(2).with_object({}) do |(flag, pair), hash|
      raise ArgumentError, "unexpected gh api flag #{flag}" unless %w[-f -F].include?(flag)

      key, value = pair.split("=", 2)
      value = JSON.parse(value) if flag == "-F" && value.match?(/\A(true|false|null|\d+)\z/)
      path = key.scan(/[^\[\]]+/)
      path[0..-2].reduce(hash) { |level, name| level[name] ||= {} }[path.last] = value
    end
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
