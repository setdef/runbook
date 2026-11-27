# frozen_string_literal: true

module ForumSetup
  # The settings of a project's category that the setup keeps right, each with
  # the value the files give and the words the report uses for it.
  class CategorySettings
    # `normalize` makes two forms that Discourse treats as one compare equal.
    Setting = Data.define(:key, :wanted, :normalize, :already, :changed) do
      def matches?(category) = normalize.call(category[key.to_s]) == normalize.call(wanted)
    end

    def initialize(site:, project:)
      address = site.address_for(project.slug)
      @all = [
        # A category with no template has a null one, and Discourse stores an
        # empty one as an empty string, so a missing template and an empty one
        # are the same.
        Setting.new(key: :topic_template, wanted: project.template, normalize: :to_s.to_proc,
                    already: "the topic template is right", changed: "set the topic template"),
        # Discourse strips and downcases an incoming address when it saves it.
        Setting.new(key: :email_in, wanted: address, normalize: ->(value) { value.to_s.strip.downcase },
                    already: "the incoming address is #{address}", changed: "set the incoming address to #{address}"),
        Setting.new(key: :email_in_allow_strangers, wanted: true, normalize: :itself.to_proc,
                    already: "mail from addresses with no forum account is on",
                    changed: "turned on mail from addresses with no forum account")
      ]
    end

    def each(&) = @all.each(&)
  end
end
