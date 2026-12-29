class FormularField < ApplicationRecord
  KINDS = %w[string textarea email date dropdown checkbox image document description].freeze
  # Kinds that offer choices, entered by the form builder one per line (choices_text).
  CHOICE_KINDS = %w[dropdown checkbox].freeze

  CUSTOM_ATTRIBUTES = %i[
    email_for_confirmation
    email_for_confirmation_subject
    email_for_confirmation_text
    drop_down_options
  ].freeze

  CUSTOM_ATTRIBUTES.each { |attr| attr_accessor attr }
  attr_writer :choices_text

  translates :name, :description, touch: true
  include MachineTranslatable

  belongs_to :formular
  delegate :projekt_phase, to: :formular

  before_validation :merge_custom_attributes_to_options
  after_create :set_key, :set_options

  validates :name, presence: true
  validates :kind, presence: true, inclusion: { in: KINDS }

  default_scope { order(:follow_up, :given_order) }

  scope :primary, -> { where(follow_up: false) }
  scope :follow_up, -> { where(follow_up: true) }
  scope :confirmation_email, -> { where(kind: "email").where("options ->> 'email_for_confirmation' = ?", "1") }

  def self.order_formular_fields(ordered_array)
    ordered_array.each_with_index do |formular_field_id, order|
      find(formular_field_id).update_column(:given_order, (order + 1))
    end
  end

  def set_custom_attributes
    CUSTOM_ATTRIBUTES.each do |attr|
      send("#{attr}=", options[attr.to_s])
    end
  end

  # A checkbox field lets citizens tick several of its choices; its answer is a list.
  def multiple_choice?
    kind == "checkbox"
  end

  # The choices of a dropdown or checkbox field, in the order the form builder entered them.
  # The form builder enters one choice per line and they are kept as a list (options["choices"]),
  # so a choice may contain commas. Fields saved before that, and writers that only know
  # drop_down_options, have the comma-separated list alone; it is read as it always was.
  def choices
    return choices_from_text unless @choices_text.nil?

    stored = options.to_h["choices"]
    return stored.map(&:to_s) if stored.is_a?(Array) && !comma_list_changed?

    comma_list.to_s.split(",").map(&:strip).compact_blank
  end

  # The choices as the form builder edits them: one per line.
  def choices_text
    @choices_text.nil? ? choices.join("\n") : @choices_text
  end

  private

    def comma_list
      drop_down_options.presence || options.to_h["drop_down_options"]
    end

    # A writer that only knows the comma-separated list has set a new one.
    def comma_list_changed?
      drop_down_options.present? && drop_down_options != options.to_h["drop_down_options"]
    end

    def choices_from_text
      @choices_text.to_s.lines.map(&:strip).compact_blank.uniq
    end

    def merge_custom_attributes_to_options
      options.delete("choices") if comma_list_changed?

      CUSTOM_ATTRIBUTES.each do |attr|
        options[attr.to_s] = send(attr) if send(attr).present?
      end

      store_choices if kind.in?(CHOICE_KINDS) && !@choices_text.nil?
    end

    # Keeps the list and, for clients that still read it, the comma-separated text.
    def store_choices
      list = choices_from_text
      options["choices"] = list
      options["drop_down_options"] = list.join(", ")
      self.drop_down_options = options["drop_down_options"]
    end

    def set_key
      update!(key: "#{name.parameterize.underscore}_#{id}")
    end

    # Added to what the field was created with: a copied e-mail field brings the
    # confirmation mail in its options.
    def set_options
      return if !kind.in?(["string", "email"])

      update!(options: options.to_h.merge(send("#{kind}_field_options").stringify_keys))
    end

    def string_field_options
      {
        validates: {
          length: { minimum: 1, maximum: 255 }
        }
      }
    end

    def email_field_options
      {
        validates: {
          format: URI::MailTo::EMAIL_REGEXP.to_s
        }
      }
    end
end
