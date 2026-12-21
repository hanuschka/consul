# frozen_string_literal: true

class Images::AiGeneratedFieldComponent < ApplicationComponent
  def initialize(form, switch_label: nil, hint: nil)
    @form = form
    @switch_label = switch_label
    @hint = hint
  end

  private

    attr_reader :hint

    def switch_label
      @switch_label.presence || t("components.images.ai_generated_field_component.switch_label")
    end

    def tooltip_title
      t("components.images.ai_generated_field_component.tooltip_title")
    end

    def tooltip_text
      t("components.images.ai_generated_field_component.tooltip_text")
    end

    def tooltip_note
      t("components.images.ai_generated_field_component.tooltip_note")
    end

    def input_name
      "#{@form.object_name}[ai_generated]"
    end

    def marked?
      @form.object.ai_generated?
    end
end
