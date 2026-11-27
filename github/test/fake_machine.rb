# frozen_string_literal: true

require "json"
require "fileutils"

# GitHub and Git, in memory. It is the runner port: `call(argv, stdin:, write:)`
# returns a RepoSetup::CommandResult, answering the `gh` and `git` commands the
# setup runs. `commands` lists every argument array it received, `writes` the
# ones sent with write: true.
class FakeMachine
  attr_reader :commands, :writes, :repositories, :remotes

  def initialize(gh: ["gh"])
    @gh = gh
    @commands = []
    @writes = []
    @repositories = {}
    @remotes = {}
    @failures = {}
    @next_id = 0
  end

  def with_repository(slug, **overrides)
    @repositories[slug] = new_repository(slug, "private" => false, "description" => nil).merge(overrides)
    self
  end

  def with_remote(path, url)
    @remotes[path] = url
    self
  end

  # Makes the next command whose arguments start with `prefix` fail with `message`.
  def fail_with(prefix, message)
    @failures[prefix] = message
  end

  def call(argv, stdin: nil, write: false)
    @commands << argv
    @writes << argv if write
    prefix, message = @failures.find { |p, _| argv.first(p.size) == p }
    return failed(message) if prefix

    argv.first(@gh.size) == @gh ? gh(argv.drop(@gh.size), stdin) : git(argv.drop(1))
  end

  def branch(slug, name)
    @repositories.fetch(slug)["branches"] << name
    @repositories.fetch(slug)["default_branch"] = name if @repositories.fetch(slug)["branches"].size == 1
  end

  private

  def new_repository(slug, extra)
    { "full_name" => slug, "node_id" => "R_#{@next_id += 1}", "default_branch" => "main", "has_wiki" => true,
      "has_projects" => true, "has_pull_requests" => true, "has_discussions" => false, "has_issues" => true,
      "issue_creation_policy" => "ALL", "branches" => [] }.merge(extra)
  end

  def gh(args, stdin)
    case args
    in ["repo", "create", slug, *flags] then create(slug, flags)
    in ["api", "graphql", "--input", "-"] then graphql(JSON.parse(stdin))
    in ["api", "-X", "PATCH", %r{\Arepos/(.+)\z}, "--input", "-"] then patch(Regexp.last_match(1), JSON.parse(stdin))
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
    done("https://github.com/#{slug}\n")
  end

  def show(slug)
    repo = @repositories[slug]
    repo ? done(JSON.generate(repo.except("branches", "issue_creation_policy"))) : not_found
  end

  def show_branch(slug, name)
    @repositories[slug]&.fetch("branches")&.include?(name) ? done("{}") : not_found
  end

  def patch(slug, body)
    return not_found unless @repositories.key?(slug)

    @repositories[slug].merge!(body)
    done(JSON.generate(@repositories[slug]))
  end

  def graphql(request)
    variables = request.fetch("variables")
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
