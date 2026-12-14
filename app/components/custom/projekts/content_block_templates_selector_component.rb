# Dialog shell of the template selector. The studio renders it from the
# layout; the newsletter editor renders the same shell with its own title,
# its saved-block context and without the blank block.
class Projekts::ContentBlockTemplatesSelectorComponent < ApplicationComponent
  TITLE_ID = "contentBlockTemplatesTitle".freeze

  def initialize(title: nil, blank_button: true, data: {})
    @title = title
    @blank_button = blank_button
    @data = data
  end

  private

    attr_reader :data

    def title
      @title.presence || selector_text("title")
    end

    def blank_button?
      @blank_button
    end

    def selector_text(key)
      t("custom.projekt.content_block_templates_selector.#{key}")
    end
end
