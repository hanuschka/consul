class Kern::Form::IconPickerComponent < ApplicationComponent
  def initialize(form:, attribute:, label:, hint: nil)
    @form = form
    @attribute = attribute
    @label = label
    @hint = hint
  end

  private

    attr_reader :form, :attribute, :label, :hint

    def icons
      Iconable::AVAILABLE_ICONS.map(&:first)
    end

    def icon_name(icon)
      icon.tr("-", " ")
    end

    def errors?
      form.object.errors[attribute].any?
    end

    def fieldset_class
      class_names("kern-fieldset", "kern-fieldset--error" => errors?)
    end

    def described_by
      token_list(form.hint_id(attribute) => hint.present?, form.error_id(attribute) => errors?).presence
    end
end
