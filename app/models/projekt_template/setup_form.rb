# The few answers a template asks for before anything is shown to the admin, and
# the same form again when one of them has to change.
class ProjektTemplate::SetupForm
  include ActiveModel::Model

  attr_reader :template, :placeholders
  attr_accessor :starts_on, :ends_on

  validate :required_placeholders_filled
  validate :placeholders_readable
  validate :amounts_readable
  validate :period_complete
  validate :ends_after_start

  def self.from_draft(draft)
    new(
      template: draft.template,
      starts_on: draft.starts_on.iso8601,
      ends_on: draft.ends_on.iso8601,
      placeholders: draft.placeholders
    )
  end

  def self.from_params(template, params)
    placeholders = template.fields.each_with_index.to_h do |field, index|
      [field.placeholder, params[attribute_for(index)]]
    end

    new(template: template, starts_on: params[:starts_on], ends_on: params[:ends_on],
        placeholders: placeholders)
  end

  def initialize(template:, starts_on: nil, ends_on: nil, placeholders: {})
    @template = template
    @starts_on = starts_on
    @ends_on = ends_on
    @placeholders = placeholders.to_h
      .slice(*template.fields.map(&:placeholder))
      .transform_values { |value| value.to_s.squish }
    amount_fields.each do |field|
      @placeholders[field.placeholder] = ProjektTemplate::Amount.normalize(@placeholders[field.placeholder])
    end

    define_placeholder_readers
  end

  # The name of a field in the form and in the errors.
  def self.attribute_for(index)
    :"placeholder_#{index}"
  end

  def state
    {
      "starts_on" => starts_on,
      "ends_on" => ends_on,
      "placeholders" => placeholders.compact_blank
    }
  end

  private

    # The fields differ from template to template, the form builder reads them
    # like any other attribute.
    def define_placeholder_readers
      template.fields.each_with_index do |field, index|
        define_singleton_method(self.class.attribute_for(index)) { placeholders[field.placeholder] }
      end
    end

    def required_placeholders_filled
      template.fields.each_with_index do |field, index|
        next if !field.required || placeholders[field.placeholder].present?

        errors.add(self.class.attribute_for(index), message(:placeholder_blank, field: field.label))
      end
    end

    def placeholders_readable
      template.fields.each_with_index do |field, index|
        value = placeholders[field.placeholder].to_s
        limit = ProjektTemplates::DraftEditor::MAX_PLACEHOLDER_LENGTH

        if value.length > limit
          errors.add(self.class.attribute_for(index),
message(:placeholder_too_long, field: field.label, count: limit))
        elsif value.match?(/[\[\]{}]/)
          errors.add(self.class.attribute_for(index), message(:placeholder_brackets, field: field.label))
        end
      end
    end

    def amount_fields
      template.fields.select { |field| field.amount && placeholders.key?(field.placeholder) }
    end

    def amounts_readable
      template.fields.each_with_index do |field, index|
        value = placeholders[field.placeholder]
        next if !field.amount || value.blank? || ProjektTemplate::Amount.parse(value)

        errors.add(self.class.attribute_for(index), message(:placeholder_amount, field: field.label))
      end
    end

    def period_complete
      errors.add(:starts_on, message(:starts_on_blank)) if parse_date(starts_on).blank?
      errors.add(:ends_on, message(:ends_on_blank)) if parse_date(ends_on).blank?
    end

    def ends_after_start
      first_day = parse_date(starts_on)
      last_day = parse_date(ends_on)
      return if first_day.blank? || last_day.blank? || last_day > first_day

      errors.add(:ends_on, message(:ends_on_not_after_start))
    end

    def message(key, **options)
      I18n.t("adm.projekts.templates.errors.#{key}", **options)
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
end
