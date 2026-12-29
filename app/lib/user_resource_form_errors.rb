# Maps the validation errors of a contribution to the fields of the sheet form.
# Every field gets one sentence that says what to do; an error that belongs to
# no field of the form ends up under :general, above the submit button.
class UserResourceFormErrors
  SCOPE = "custom.user_resources.sheet.errors".freeze

  # Field of the form => attributes of the contribution that feed it.
  FIELDS = {
    title: [:title],
    description: [:description],
    labels: [:projekt_labels],
    sentiment: [:sentiment_id, :sentiment],
    category: [:deficiency_report_category_id, :category],
    map: [:map_location],
    terms: [:resource_terms],
    video: [:video_url],
    image: [:image],
    documents: [:documents]
  }.freeze

  attr_reader :resource

  def initialize(resource)
    @resource = resource
  end

  # The sentences the browser shows before the form is sent at all.
  def self.client_messages(title_min_length:)
    {
      title_blank: I18n.t("#{SCOPE}.title_blank"),
      title_too_short: I18n.t("#{SCOPE}.title_too_short", count: title_min_length),
      description_blank: I18n.t("#{SCOPE}.description_blank"),
      labels_blank: I18n.t("#{SCOPE}.labels_blank"),
      sentiment_blank: I18n.t("#{SCOPE}.sentiment_blank"),
      category_blank: I18n.t("#{SCOPE}.category_blank"),
      map_blank: I18n.t("#{SCOPE}.map_blank"),
      terms_accepted: I18n.t("#{SCOPE}.terms_accepted"),
      video_invalid: I18n.t("#{SCOPE}.video_invalid"),
      general: I18n.t("#{SCOPE}.general")
    }
  end

  def to_h
    @to_h ||= field_messages.merge(general_message).compact
  end

  private

    def field_messages
      FIELDS.to_h do |field, attributes|
        [field, message_for(field, leading_error(errors_on(attributes)))]
      end
    end

    # An empty field is also too short: "please enter" is the sentence that helps.
    def leading_error(errors)
      errors.find { |error| error.type == :blank } || errors.first
    end

    def message_for(field, error)
      return if error.nil?

      I18n.t("#{SCOPE}.#{field}_#{error_type(field, error)}", count: error.options[:count], default: error.message)
    end

    # A model that only checks the length (budget proposals) calls an empty
    # title too short; the citizen still reads "please enter a title".
    def error_type(field, error)
      empty = error.type == :too_short && field == :title && resource.try(:title).blank?

      empty ? :blank : error.type
    end

    def general_message
      messages = unmapped_errors.map(&:full_message).uniq

      { general: messages.to_sentence.presence }
    end

    def errors_on(attributes)
      resource.errors.select { |error| attributes.include?(base_attribute(error)) }
    end

    def unmapped_errors
      mapped = FIELDS.values.flatten

      resource.errors.reject { |error| mapped.include?(base_attribute(error)) }
    end

    # Translated attributes are validated on the translation ("translations.title"),
    # nested records on themselves ("image.attachment"): the field is the same.
    def base_attribute(error)
      error.attribute.to_s.delete_prefix("translations.").split(".").first.to_sym
    end
end
