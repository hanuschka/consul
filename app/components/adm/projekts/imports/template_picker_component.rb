# The templates a projekt can be started from. A link per template, so the
# choice works the same way with a keyboard and without the AI.
class Adm::Projekts::Imports::TemplatePickerComponent < ApplicationComponent
  def initialize(templates: ProjektTemplate.all)
    @templates = templates
  end

  def render?
    templates.any?
  end

  private

    attr_reader :templates

    def phases_label(template)
      t("adm.projekts.imports.summary.phases_count", count: template.phases.size)
    end
end
