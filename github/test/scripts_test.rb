# frozen_string_literal: true

require "minitest/autorun"
require "rbconfig"
require "open3"
require "shellwords"
require "tmpdir"
require "fileutils"

# Runs each GitHub script as a person would, in a fresh Ruby process that
# loads nothing but what the script requires itself, against a stub in place
# of `gh`. A constant the code uses without requiring its library passes
# every other test, because the test helper loads that library, and fails here.
class GithubScriptsTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  # A stand-in for gh, a Ruby script so that Windows can run it too.
  GH = <<~'RUBY'
    answer =
      case ARGV.join(" ")
      when "api user --jq .login" then "some-person"
      when "api repos/setdef/widget"
        '{"node_id":"N","owner":{"login":"setdef","type":"Organization"},"private":false,"default_branch":"trunk","has_wiki":false,"has_projects":false,"has_issues":true,"has_discussions":true,"permissions":{"admin":true}}'
      when "api --paginate repos/setdef/widget/tags?per_page=100 --jq .[].name" then nil
      when "api repos/setdef/widget/private-vulnerability-reporting" then '{"enabled":true}'
      when "api --paginate repos/setdef/widget/keys?per_page=100 --jq .[] | select(.read_only | not) | .title | @json" then nil
      when "api repos/setdef/widget/immutable-releases" then '{"enabled":true,"enforced_by_owner":false}'
      when "api repos/setdef/widget/rulesets?includes_parents=false&per_page=100"
        '[{"id":1,"name":"Release tags","target":"tag"},{"id":2,"name":"Release 1.0.0","target":"tag"}]'
      when "api repos/setdef/widget/rulesets/1"
        '{"name":"Release tags","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/**/v[0-9]*"],"exclude":[]}},"rules":[{"type":"update"},{"type":"deletion"}],"bypass_actors":[]}'
      when "api repos/setdef/widget/rulesets/2"
        '{"name":"Release 1.0.0","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/**/v1.0.0"],"exclude":[]}},"rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"}],"bypass_actors":[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"}]}'
      when "api repos/setdef/widget/interaction-limits"
        '{"limit":"collaborators_only","origin":"repository","expires_at":"2999-01-01T00:00:00Z"}'
      when /\Aapi graphql / then '{"data":{"repository":{"issueCreationPolicy":"COLLABORATORS_ONLY"}}}'
      when "api repos/setdef/widget/invitations?per_page=100",
           "api repos/setdef/widget/collaborators?affiliation=direct&per_page=100" then "[]"
      when "api repos/setdef/widget/collaborators/some-account/permission" then '{"role_name":"maintain"}'
      else
        warn "stub gh: unexpected arguments: #{ARGV.join(' ')}"
        exit 1
      end
    puts answer if answer
  RUBY

  def setup
    @dir = Dir.mktmpdir
    stub = File.join(@dir, "gh.rb")
    File.write(stub, GH)
    File.write(File.join(@dir, "github.yml"), "collaborators:\n  some-account: maintain\n")
    File.write(File.join(@dir, "widget.yml"), "github:\n  repository: setdef/widget\n  visibility: public\n")
    @gh = Shellwords.join([RbConfig.ruby, stub])
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_audit_runs_in_a_fresh_process
    out, err, status = run_script("github/audit/audit.rb", "--gh", @gh, "--config", File.join(@dir, "github.yml"),
                                  File.join(@dir, "widget.yml"))

    assert_equal ["", 0], [err, status.exitstatus]
    assert_includes out, "setdef/widget: nothing has drifted."
  end

  def test_new_repo_setup_runs_in_a_fresh_process
    out, err, status = run_script("github/new_repo_setup/new_repo_setup.rb", "--dry-run", "--gh", @gh,
                                  "--config", File.join(@dir, "github.yml"), "--path", File.join(@dir, "clone"),
                                  File.join(@dir, "widget.yml"))

    assert_equal ["", 0], [err, status.exitstatus]
    assert_includes out, "Would run: git init -b trunk #{File.join(@dir, 'clone')}"
  end

  # Of these, only the new-repository script reads app_key, and only for a
  # project file with cutter_app: true, so a mistake in it stops neither for
  # another project.
  def test_a_malformed_app_key_stops_neither_the_audit_nor_the_new_repository_script_for_a_project_without_the_app
    File.write(File.join(@dir, "github.yml"), "app_key:\n  op_reference: op://V/I\n  file: [a]\n", mode: "a")
    config = File.join(@dir, "github.yml")

    _, err, status = run_script("github/audit/audit.rb", "--gh", @gh, "--config", config, File.join(@dir, "widget.yml"))
    assert_equal ["", 0], [err, status.exitstatus]
    _, err, status = run_script("github/new_repo_setup/new_repo_setup.rb", "--dry-run", "--gh", @gh, "--config", config,
                                "--path", File.join(@dir, "clone"), File.join(@dir, "widget.yml"))
    assert_equal ["", 0], [err, status.exitstatus]
  end

  def test_register_app_runs_in_a_fresh_process_and_a_dry_run_writes_nothing
    key = File.join(@dir, "cutter.pem")
    File.write(File.join(@dir, "github.yml"), "app_key:\n  file: #{key}\n", mode: "a")
    out, err, status = run_script("github/register_app/register_app.rb", "--dry-run", "--config", File.join(@dir, "github.yml"))

    assert_equal ["", 0], [err, status.exitstatus]
    assert_includes out, "Would change: wrote its private key to #{key}"
    refute File.exist?(key)
  end

  # A stand-in for op: the vault exists, and the item doesn't.
  OP = <<~'RUBY'
    case ARGV
    in ["vault", "get", "Private"] then exit 0
    in ["item", "get", "Cutter", "--vault", "Private"]
      warn %("Cutter" isn't an item in the "Private" vault. Specify the item with its UUID, name, or domain.)
      exit 1
    end
  RUBY

  def test_register_app_runs_op_in_a_fresh_process
    File.write(File.join(@dir, "op.rb"), OP)
    File.write(File.join(@dir, "github.yml"), "app_key:\n  op_reference: op://Private/Cutter/private key\n", mode: "a")
    out, err, status = run_script("github/register_app/register_app.rb", "--dry-run", "--config", File.join(@dir, "github.yml"),
                                  "--op", Shellwords.join([RbConfig.ruby, File.join(@dir, "op.rb")]))

    assert_equal 0, status.exitstatus, err
    assert_includes err, "About to check that the vault Private has no item named Cutter"
    assert_includes out, "Would change: saved its private key in 1Password as op://Private/Cutter/private key"
  end

  private

  def run_script(script, *args)
    env = { "RUBYOPT" => nil, "RUBYLIB" => nil }
    Open3.capture3(env, RbConfig.ruby, File.join(ROOT, script), *args, chdir: @dir)
  end
end
