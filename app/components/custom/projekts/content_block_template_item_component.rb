class Projekts::ContentBlockTemplateItemComponent < ApplicationComponent
  def initialize(template_name:, template_dir:)
    @template_name = template_name
    @template_dir = template_dir
  end

  private

    attr_reader :template_name, :template_dir

    def template_path
      "#{template_dir}/#{template_name}"
    end

    def display_name
      t("custom.newsletters.content_block_templates_selector.email_defaults.#{template_name}",
        default: template_name.to_s.humanize)
    end
end
