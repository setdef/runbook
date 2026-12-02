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
  GH = <<~'SH'
    #!/bin/sh
    case "$*" in
      "api user --jq .login") echo some-person ;;
      "api repos/setdef/widget")
        echo '{"node_id":"N","private":false,"default_branch":"trunk","has_wiki":false,"has_projects":false,"has_discussions":true,"permissions":{"admin":true}}' ;;
      "api --paginate repos/setdef/widget/tags?per_page=100 --jq .[].name") ;;
      "api repos/setdef/widget/private-vulnerability-reporting") echo '{"enabled":true}' ;;
      "api repos/setdef/widget/immutable-releases") echo '{"enabled":true,"enforced_by_owner":false}' ;;
      "api repos/setdef/widget/rulesets?includes_parents=false&per_page=100")
        echo '[{"id":1,"name":"Release tags","target":"tag"},{"id":2,"name":"Release 1.0.0","target":"tag"}]' ;;
      "api repos/setdef/widget/rulesets/1")
        echo '{"name":"Release tags","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/**/v[0-9]*"],"exclude":[]}},"rules":[{"type":"update"},{"type":"deletion"}],"bypass_actors":[]}' ;;
      "api repos/setdef/widget/rulesets/2")
        echo '{"name":"Release 1.0.0","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/**/v1.0.0"],"exclude":[]}},"rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"}],"bypass_actors":[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"}]}' ;;
      "api graphql "*) echo '{"data":{"repository":{"issueCreationPolicy":"COLLABORATORS_ONLY"}}}' ;;
      "api repos/setdef/widget/invitations?per_page=100" | "api repos/setdef/widget/collaborators?affiliation=direct&per_page=100") echo '[]' ;;
      "api repos/setdef/widget/collaborators/some-account/permission") echo '{"role_name":"maintain"}' ;;
      *) echo "stub gh: unexpected arguments: $*" >&2; exit 1 ;;
    esac
  SH

  def setup
    @dir = Dir.mktmpdir
    stub = File.join(@dir, "gh")
    File.write(stub, GH)
    File.chmod(0o755, stub)
    File.write(File.join(@dir, "github.yml"), "collaborators:\n  some-account: maintain\n")
    File.write(File.join(@dir, "widget.yml"), "github:\n  repository: setdef/widget\n  visibility: public\n")
    @gh = Shellwords.escape(stub)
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

  def test_register_app_runs_in_a_fresh_process_and_a_dry_run_contacts_no_one
    key = File.join(@dir, "cutter.pem")
    out, err, status = run_script("github/register_app/register_app.rb", "--dry-run", "--key-file", key)

    assert_equal ["", 0], [err, status.exitstatus]
    assert_includes out, "Would change: wrote its private key to #{key}"
    refute File.exist?(key)
  end

  private

  def run_script(script, *args)
    env = { "RUBYOPT" => nil, "RUBYLIB" => nil }
    Open3.capture3(env, RbConfig.ruby, File.join(ROOT, script), *args, chdir: @dir)
  end
end
