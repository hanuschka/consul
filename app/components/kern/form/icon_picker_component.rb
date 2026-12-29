class Kern::Form::IconPickerComponent < ApplicationComponent
  # Admins find icons by German or English words, whatever the page locale
  SEARCH_LOCALES = %i[de en].freeze
  STUDIO_SCOPE = "custom.projekts.page.content_block_icon_picker".freeze

  # Search terms per locale, built once per process; translations change only with a deploy
  SEARCH_TERMS_BY_LOCALE = Concurrent::Map.new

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

    def search_terms(icon)
      SEARCH_TERMS_BY_LOCALE.compute_if_absent(I18n.locale) { build_search_terms }[icon]
    end

    def build_search_terms
      icons.index_with do |icon|
        translation_key = icon.tr("-", "_")
        studio_terms = SEARCH_LOCALES.flat_map do |locale|
          %w[icons keywords].map do |group|
            I18n.t("#{STUDIO_SCOPE}.#{group}.#{translation_key}", locale: locale, default: "")
          end
        end

        [icon_name(icon), *studio_terms].compact_blank.join(" ")
      end
    end

    def search_field_id
      form.field_id(attribute, :search)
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
