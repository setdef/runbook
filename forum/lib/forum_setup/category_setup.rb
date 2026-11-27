# frozen_string_literal: true

require_relative "request_failed"

module ForumSetup
  # Brings one project's category to the state its config describes. Safe to
  # run again: it creates the category only when none has the slug, and the
  # other steps set values.
  class CategorySetup
    def initialize(site:, project:, discourse:)
      @site = site
      @project = project
      @discourse = discourse
    end

    def call
      category = @discourse.find_category(@project.slug) || @discourse.create_category(@project.creation_body)
      @discourse.update_category(category.fetch("id"), category_settings)
      post_id = @discourse.first_post_id(about_topic_id(category))
      @discourse.replace_post(post_id, raw: @project.about, edit_reason: "Describe the #{@project.name} category")
    end

    private

    def category_settings
      { topic_template: @project.template,
        email_in: @site.address_for(@project.slug),
        email_in_allow_strangers: true }
    end

    def about_topic_id(category)
      # topic_url is a path such as /t/about-the-widget-category/60
      category["topic_url"]&.split("/")&.last ||
        raise(RequestFailed, "the forum gave no About topic for category #{category['id']}")
    end
  end
end
