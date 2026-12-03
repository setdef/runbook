# frozen_string_literal: true

require_relative "test_helper"

class CliTest < Minitest::Test
  include ConfigFiles

  KEY = "secret-key"
  ROOT = File.expand_path("../..", __dir__)

  def setup
    super
    @out = StringIO.new
    @err = StringIO.new
    @forum = FakeDiscourse.new(api_key: KEY)
    @github = FakeGithub.new
  end

  def run_cli(*argv, key_runner: ->(_argv) { [KEY, true] }, gateway: @forum, cwd: path(""), windows: false, key_mode: 0o600)
    ForumSetup::Cli.new(argv, default_site: path("forum.yml"), help: "HELP TEXT\n", home: path(""), cwd: cwd,
                              out: @out, err: @err, key_runner: key_runner, gateway: gateway,
                              github_gateway: @github, windows: windows,
                              key_stat: ->(_file) { Struct.new(:mode).new(0o100000 | key_mode) }).run
  end

  def widget = @forum.categories["widget"]
  def topic_id = @forum.topic_id_of(widget)

  def test_creates_a_missing_category_and_sets_it_up
    assert_equal 0, run_cli(path("widget.yml"))

    post_id = @forum.posts[topic_id][:id]
    assert_equal ["GET /c/widget/show.json", "POST /categories.json", "PUT /categories/#{widget['id']}.json",
                  "GET /t/#{topic_id}.json", "GET /posts/#{post_id}.json", "PUT /posts/#{post_id}.json"],
                 @forum.verbs
    assert_equal "Widget", widget["name"]
    assert_equal "emoji", widget["style_type"]
    assert_equal "replies+widget@forum.example.com", widget["email_in"]
    assert_equal true, widget["email_in_allow_strangers"]
    assert_equal "**What I ran:**\n\n**What happened:**\n", widget["topic_template"]
  end

  def test_updates_an_existing_category_without_creating_another
    @forum.with_category("widget")

    assert_equal 0, run_cli(path("widget.yml"))

    refute_includes @forum.verbs, "POST /categories.json"
    assert_equal 1, @forum.categories.size
    assert_equal "replies+widget@forum.example.com", widget["email_in"]
  end

  def test_running_twice_leaves_the_same_forum
    run_cli(path("widget.yml"))
    first = Marshal.load(Marshal.dump([@forum.categories, @forum.posts]))

    assert_equal 0, run_cli(path("widget.yml"))

    assert_equal first, [@forum.categories, @forum.posts]
    assert_equal 1, @forum.verbs.count("POST /categories.json")
  end

  def test_reports_each_change_on_a_new_category
    run_cli(path("widget.yml"))

    assert_equal <<~REPORT, @out.string
      Changed: created the category widget
      Changed: set the topic template
      Changed: set the incoming address to replies+widget@forum.example.com
      Changed: turned on mail from addresses with no forum account
      Changed: replaced the text of the About post
    REPORT
  end

  def test_running_again_reports_what_is_already_right_and_sends_no_change
    run_cli(path("widget.yml"))
    @out.truncate(0)
    @out.rewind
    @forum.requests.clear

    assert_equal 0, run_cli(path("widget.yml"))

    assert_equal <<~REPORT, @out.string
      Already: the topic template is right
      Already: the incoming address is replies+widget@forum.example.com
      Already: mail from addresses with no forum account is on
      Already: the About post is right
      Nothing to change.
    REPORT
    assert(@forum.requests.all? { |r| r.verb == "GET" })
  end

  def test_sets_only_the_settings_that_differ
    @forum.with_category("widget", "topic_template" => "**What I ran:**\n\n**What happened:**\n",
                                   "email_in" => "Replies+Widget@forum.example.com ", "email_in_allow_strangers" => false,
                         topic_raw: "About \"Widget\"\n\nSecond paragraph.")

    run_cli(path("widget.yml"))

    assert_includes @out.string, "Already: the topic template is right\n"
    assert_includes @out.string, "Already: the incoming address is replies+widget@forum.example.com\n"
    assert_includes @out.string, "Changed: turned on mail from addresses with no forum account\n"
    assert_includes @out.string, "Already: the About post is right\n"
    refute_includes @out.string, "Nothing to change."
    assert_equal({ "email_in_allow_strangers" => true },
                 JSON.parse(@forum.requests.find { |r| r.verb == "PUT" }.body))
    assert_equal ["PUT /categories/#{widget['id']}.json"], @forum.verbs.grep(/\APUT/)
  end

  def test_a_changed_template_and_description_are_reported_and_sent
    @forum.with_category("widget", "topic_template" => "old", "email_in" => "replies+widget@forum.example.com",
                                   "email_in_allow_strangers" => true, topic_raw: "Old text")

    run_cli(path("widget.yml"))

    assert_equal <<~REPORT, @out.string
      Already: the incoming address is replies+widget@forum.example.com
      Already: mail from addresses with no forum account is on
      Changed: set the topic template
      Changed: replaced the text of the About post
    REPORT
  end

  def test_a_missing_template_and_an_empty_one_are_the_same_so_nothing_is_sent
    write("widget/template.md", "")
    @forum.with_category("widget", "topic_template" => nil, "email_in" => "replies+widget@forum.example.com",
                                   "email_in_allow_strangers" => true, topic_raw: "About \"Widget\"\n\nSecond paragraph.")

    assert_equal 0, run_cli(path("widget.yml"))

    assert_includes @out.string, "Already: the topic template is right\n"
    assert_equal ["GET /c/widget/show.json", "GET /t/#{topic_id}.json", "GET /posts/#{@forum.posts[topic_id][:id]}.json"],
                 @forum.verbs
  end

  def test_an_empty_template_is_the_same_as_a_stored_empty_one
    write("widget/template.md", "")
    @forum.with_category("widget", "topic_template" => "", "email_in" => "replies+widget@forum.example.com",
                                   "email_in_allow_strangers" => true)

    run_cli(path("widget.yml"))

    assert_includes @out.string, "Already: the topic template is right\n"
  end

  def test_an_empty_template_clears_a_template_the_forum_has
    write("widget/template.md", "")
    @forum.with_category("widget", "topic_template" => "old", "email_in" => "replies+widget@forum.example.com",
                                   "email_in_allow_strangers" => true)

    run_cli(path("widget.yml"))

    assert_includes @out.string, "Changed: set the topic template\n"
    assert_equal({ "topic_template" => "" }, JSON.parse(@forum.requests.find { |r| r.verb == "PUT" }.body))
  end

  def test_a_dry_run_reports_what_it_would_change
    run_cli("--dry-run", path("widget.yml"))

    assert_includes @out.string, "Would change: set the topic template\n"
    assert_includes @out.string, "Would change: replaced the text of the About post\n"
  end

  def test_replaces_the_first_post_of_the_about_topic
    @forum.with_category("widget", topic_raw: "Old text")

    run_cli(path("widget.yml"))

    assert_equal "About \"Widget\"\n\nSecond paragraph.", @forum.posts[topic_id][:raw]
  end

  def test_sends_the_key_and_user_in_headers
    run_cli(path("widget.yml"))

    assert(@forum.requests.all? { |r| r.headers["Api-Key"] == KEY && r.headers["Api-Username"] == "admin" })
  end

  def test_says_on_stderr_what_it_is_about_to_do_before_each_request
    run_cli(path("widget.yml"))

    assert_equal @forum.requests.size, @err.string.lines.grep(/\AAbout to /).size
    refute_includes @out.string, "About to"
  end

  def test_never_prints_the_key
    run_cli(path("widget.yml"))
    run_cli("--dry-run", path("widget.yml"))

    refute_includes @out.string + @err.string, KEY
  end

  def test_dry_run_sends_nothing_and_masks_the_key
    assert_equal 0, run_cli("--dry-run", path("widget.yml"))

    assert_empty @forum.requests
    assert_includes @out.string, "GET https://forum.example.com/c/widget/show.json"
    assert_includes @out.string, "PUT https://forum.example.com/posts/POST_ID.json"
    assert_includes @out.string, "Api-Key: ********"
    refute_includes @out.string, KEY
  end

  def test_a_failed_request_exits_1_with_the_status_and_discourse_errors
    @forum.fail_with("POST /categories.json", 422, JSON.generate(errors: ["Name has already been taken", "Slug is invalid"]))

    assert_equal 1, run_cli(path("widget.yml"))

    assert_includes @err.string, "POST /categories.json failed with HTTP 422"
    assert_includes @err.string, "Name has already been taken"
    assert_includes @err.string, "Slug is invalid"
  end

  def test_a_failed_request_that_is_not_json_still_reports_its_status
    @forum.fail_with("GET /c/widget/show.json", 502, "<html>Bad Gateway</html>")

    assert_equal 1, run_cli(path("widget.yml"))
    assert_includes @err.string, "HTTP 502"
    assert_includes @err.string, "Bad Gateway"
  end

  def test_a_wrong_key_is_a_failed_request
    assert_equal 1, run_cli(path("widget.yml"), key_runner: ->(_argv) { ["wrong", true] })
    assert_includes @err.string, "HTTP 403"
  end

  def test_a_missing_site_file_exits_2
    File.delete(path("forum.yml"))

    assert_equal 2, run_cli(path("widget.yml"))
    assert_includes @err.string, "forum.yml: no such file"
    assert_empty @forum.requests
  end

  def test_a_relative_site_file_is_taken_from_the_current_folder
    write("here/other.yml", "garbage: 1\n")

    assert_equal 2, run_cli("--site", "other.yml", path("widget.yml"), cwd: path("here"))
    assert_includes @err.string, path("here/other.yml")
  end

  def test_a_site_file_that_starts_with_a_tilde_is_taken_from_the_home_folder
    write("other.yml", "garbage: 1\n")

    assert_equal 2, run_cli("--site", "~/other.yml", path("widget.yml"), cwd: path("here"))
    assert_includes @err.string, path("other.yml")
  end

  def test_a_site_file_without_a_url_exits_2
    write("forum.yml", ConfigFiles::SITE.sub(/^url:.*\n/, ""))

    assert_equal 2, run_cli(path("widget.yml"))
    assert_includes @err.string, "missing url"
  end

  def test_a_key_command_that_fails_exits_2
    assert_equal 2, run_cli(path("widget.yml"), key_runner: ->(_argv) { ["", false] })
    assert_includes @err.string, "op could not give the API key"
  end

  def test_a_key_command_that_runs_past_its_time_limit_stops_the_script_with_2_and_names_the_command
    timeout = ->(_argv) { raise ForumSetup::ConfigError, "op did not finish within 120 seconds, so the script stopped it" }

    assert_equal 2, run_cli(path("widget.yml"), key_runner: timeout)
    assert_includes @err.string, "op did not finish within 120 seconds, so the script stopped it"
    assert_empty @forum.verbs
  end

  def test_a_key_file_that_others_can_read_exits_2_before_any_request
    key_file = path("key")
    File.write(key_file, KEY)
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "file: #{key_file}"))

    assert_equal 2, run_cli(path("widget.yml"), key_mode: 0o644)
    assert_includes @err.string, "chmod 600"
    assert_empty @forum.requests
  end

  def test_a_key_file_only_its_owner_can_read_is_the_key
    key_file = path("key")
    File.write(key_file, "#{KEY}\n")
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "file: #{key_file}"))

    assert_equal 0, run_cli(path("widget.yml"), key_runner: ->(_argv) { flunk "ran a command" })
    refute_includes @err.string, "Windows"
  end

  def test_on_windows_a_key_file_is_the_key_whatever_its_mode_and_the_run_warns_on_standard_error
    key_file = path("key")
    File.write(key_file, "#{KEY}\n")
    write("forum.yml", ConfigFiles::SITE.sub(/op_reference: .*/, "file: #{key_file}"))

    assert_equal 0, run_cli(path("widget.yml"), windows: true, key_mode: 0o644)
    assert_includes @err.string, "#{key_file} holds the API key, and this script can't check who may read it on Windows"
    refute_includes @err.string, KEY
  end

  def test_an_address_pattern_without_the_slug_placeholder_exits_2
    write("forum.yml", ConfigFiles::SITE.sub("%{slug}", "%{name}"))

    assert_equal 2, run_cli(path("widget.yml"))
    assert_includes @err.string, "%{slug}"
  end

  def test_a_missing_markdown_file_exits_2
    File.delete(path("widget/about.md"))

    assert_equal 2, run_cli(path("widget.yml"))
  end

  def test_a_color_that_is_not_six_hexadecimal_digits_exits_2_before_any_request
    write("widget.yml", ConfigFiles::PROJECT.sub('text_color: "000000"', "text_color: 000000"))

    assert_equal 2, run_cli(path("widget.yml"))
    assert_includes @err.string, "#{path('widget.yml')}: forum.text_color"
    assert_empty @forum.verbs
  end

  def test_no_project_file_and_unknown_options_exit_2
    assert_equal 2, run_cli
    assert_equal 2, run_cli("--bogus", path("widget.yml"))
  end

  def with_github_part
    write("widget.yml", "github:\n  repository: setdef/widget\n  visibility: public\n#{ConfigFiles::PROJECT}")
  end

  def test_a_project_with_a_github_repository_that_exists_adds_no_to_do
    with_github_part
    @github.with_repository("setdef/widget")

    assert_equal 0, run_cli(path("widget.yml"))

    refute_includes @out.string, "To do"
    assert_equal ["GET https://api.github.com/repos/setdef/widget"], @github.requests.map { |r| "#{r.verb} #{r.url}" }
  end

  def test_a_declared_github_repository_that_does_not_exist_is_reported_and_decides_nothing
    with_github_part

    assert_equal 0, run_cli(path("widget.yml"))

    assert_includes @out.string, "To do: GitHub answered 404, not 200, for https://api.github.com/repos/setdef/widget. If setdef/widget " \
                 "doesn't exist yet, run the repository setup: ruby #{ROOT}/github/new_repo_setup/new_repo_setup.rb " \
                 "#{path('widget.yml')}\n"
    assert_equal "Widget", widget["name"]
  end

  def test_the_to_do_command_names_the_project_file_by_its_absolute_path_when_given_a_relative_one
    with_github_part

    Dir.chdir(path("")) { run_cli("widget.yml") }

    assert_includes @out.string, "new_repo_setup.rb #{path('widget.yml')}\n"
  end

  def test_a_github_that_does_not_answer_is_reported_and_does_not_fail_the_run
    with_github_part
    @github.fail_with("connection refused")

    assert_equal 0, run_cli(path("widget.yml"))

    assert_match(/To do: .*setdef\/widget.*connection refused/m, @out.string)
    assert_includes @out.string, "To do: The repository setdef/widget was not checked: connection refused. If setdef/widget"
  end

  def test_says_on_stderr_before_it_asks_github_about_the_repository
    with_github_part
    @github.with_repository("setdef/widget")

    run_cli(path("widget.yml"))

    assert_equal "About to ask GitHub whether the repository setdef/widget exists: " \
                 "GET https://api.github.com/repos/setdef/widget\n", @err.string.lines.last
    refute_includes @out.string, "About to"
  end

  def test_a_dry_run_says_on_stderr_before_it_asks_github_about_the_repository
    with_github_part

    run_cli("--dry-run", path("widget.yml"))

    assert_includes @err.string, "About to ask GitHub whether the repository setdef/widget exists: " \
                                 "GET https://api.github.com/repos/setdef/widget\n"
  end

  def test_the_forum_key_is_never_sent_to_github
    with_github_part
    run_cli(path("widget.yml"))

    assert(@github.requests.none? { |r| r.headers.values.any? { |v| v.include?(KEY) } })
  end

  def test_a_project_without_a_github_part_makes_no_github_request
    run_cli(path("widget.yml"))

    assert_empty @github.requests
  end

  def test_help_prints_the_man_page_and_exits_0
    assert_equal 0, run_cli("--help")
    assert_equal "HELP TEXT\n", @out.string
  end
end
