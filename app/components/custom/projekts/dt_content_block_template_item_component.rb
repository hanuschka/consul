class Projekts::DtContentBlockTemplateItemComponent < ApplicationComponent
  PREVIEW_IFRAME_SRC_PATTERN = /<iframe\b(?![^>]*\bclass=)([^>]*?)\ssrc="/i

  def initialize(template:)
    @template = template
  end

  private

    attr_reader :template

    def template_id
      template["id"]
    end

    def template_name
      template["name"]
    end

    def template_content
      template["content"]
    end

    # The catalogue names many templates technically ("text-plain"); the
    # selector shows a translated name per template id and falls back to the
    # catalogue name for templates without one.
    def display_name
      return template_name.to_s if template_id.blank?

      t("custom.projekt.content_block_templates_selector.template_names.#{template_id}",
        default: template_name.to_s)
    end

    def preview_content
      template_content.gsub(PREVIEW_IFRAME_SRC_PATTERN) do
        "<iframe class=\"js-template-preview-iframe\"#{Regexp.last_match(1)} data-preview-src=\""
      end
    end

    def hidden?
      template["hidden"] == true
    end

    def hidden_until_date
      ContentBlockTemplates::Visibility.hidden_until_date(template)
    end

    def hidden_by_date?
      return false if hidden?

      ContentBlockTemplates::Visibility.hidden_until_future?(template)
    end

    def badges
      badge = Projekts::ContentBlockTemplateTileComponent::Badge
      list = []
      list << badge.new("-hidden", "fas fa-eye-slash", visibility_text("hidden")) if hidden?

      if hidden_by_date?
        date = l(hidden_until_date, format: :long)
        list << badge.new("-hidden-until", "fas fa-clock", visibility_text("hidden_until", date: date))
      end

      list
    end

    def visibility_text(key, **options)
      t("custom.projekt.content_block_templates_selector.visibility.#{key}", **options)
    end
end
