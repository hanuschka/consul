class FormularField < ApplicationRecord
  KINDS = %w[string textarea email date dropdown checkbox image document description].freeze
  # Kinds whose choices the form builder lists in drop_down_options.
  CHOICE_KINDS = %w[dropdown checkbox].freeze

  CUSTOM_ATTRIBUTES = %i[
    email_for_confirmation
    email_for_confirmation_subject
    email_for_confirmation_text
    drop_down_options
  ].freeze

  CUSTOM_ATTRIBUTES.each { |attr| attr_accessor attr }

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
  def choices
    list = drop_down_options.presence || options.to_h["drop_down_options"]
    list.to_s.split(",").map(&:strip).compact_blank
  end

  private

    def merge_custom_attributes_to_options
      CUSTOM_ATTRIBUTES.each do |attr|
        options[attr] = send(attr) if send(attr).present?
      end
    end

    def set_key
      update!(key: "#{name.parameterize.underscore}_#{id}")
    end

    def set_options
      update!(options: send("#{kind}_field_options")) if kind.in?(["string", "email"])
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
