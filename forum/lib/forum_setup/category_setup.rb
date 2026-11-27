# frozen_string_literal: true

require_relative "category_settings"
require_relative "request_failed"

module ForumSetup
  # Brings one project's category to the state its config describes, and says
  # in `report` what it changed and what was right already. Safe to run
  # again: it creates the category only when none has the slug, and sends a
  # setting or the About text only when the forum's differs.
  class CategorySetup
    def initialize(site:, project:, discourse:, report:)
      @project = project
      @discourse = discourse
      @report = report
      @settings = CategorySettings.new(site: site, project: project)
    end

    def call
      category = @discourse.find_category(@project.slug) || create_category
      update_settings(category)
      replace_about(category)
    end

    private

    def create_category
      category = @discourse.create_category(@project.creation_body)
      @report.changed("created the category #{@project.slug}")
      category
    end

    def update_settings(category)
      differing = {}
      @settings.each do |setting|
        if setting.matches?(category)
          @report.unchanged(setting.already)
        else
          @report.changed(setting.changed)
          differing[setting.key] = setting.wanted
        end
      end
      @discourse.update_category(category.fetch("id"), differing) unless differing.empty?
    end

    def replace_about(category)
      post_id = @discourse.first_post_id(about_topic_id(category))
      # Discourse drops trailing whitespace from a post when it saves it.
      return @report.unchanged("the About post is right") if @discourse.post_raw(post_id) == @project.about.rstrip

      @discourse.replace_post(post_id, raw: @project.about, edit_reason: "Describe the #{@project.name} category")
      @report.changed("replaced the text of the About post")
    end

    def about_topic_id(category)
      # topic_url is a path such as /t/about-the-widget-category/60
      category["topic_url"]&.split("/")&.last ||
        raise(RequestFailed, "the forum gave no About topic for category #{category['id']}")
    end
  end
end
