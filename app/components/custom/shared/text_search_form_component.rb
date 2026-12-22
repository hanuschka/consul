class Shared::TextSearchFormComponent < ApplicationComponent
  attr_reader :i18n_namespace, :input_extra_class, :input_id

  def initialize(
    i18n_namespace:,
    url: nil,
    remote: false,
    disable_reset_button_submit: false,
    standalone: false,
    input_extra_class: nil,
    input_id: "search_text",
    placeholder: nil
  )
    @i18n_namespace = i18n_namespace
    @url = url
    @remote = remote
    @disable_reset_button_submit = disable_reset_button_submit
    @standalone = standalone
    @input_extra_class = input_extra_class
    @input_id = input_id
    @placeholder = placeholder
  end

  # What the field searches, as its placeholder and its name; without one the general text.
  def placeholder
    @placeholder.presence || t("placeholder", scope: i18n_namespace)
  end

  # The visible placeholder without its trailing dots: the name a screen reader announces
  # holds the words a speech user sees (WCAG 2.5.3).
  def input_label
    placeholder.to_s.sub(/\s*(\.\.\.|…)\z/, "").presence ||
      t("custom.accessibility.search.search_input.aria-label")
  end

  def standalone?
    @standalone
  end

  def disable_reset_button_submit?
    @disable_reset_button_submit
  end

  def remote_attribute
    @remote
  end

  def form_url
    @url.presence || ""
  end

  def other_query_params_from_current_path
    request.query_parameters&.except("utf8", "page", "search").presence || {}
  end

  def input_classes
    ["input-group-field", "js-text-search-form-search-input", input_extra_class].compact.join(" ")
  end
end
