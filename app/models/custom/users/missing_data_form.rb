# frozen_string_literal: true

# What an account lacks, filled in where the citizen stands (Users::MissingDataFormComponent):
# under a poll the postcode and the date of birth a restriction of the phase asks for, on
# "Mein Konto" also the name and the address.
# Only what the account has left empty is written: what is there changes through the form
# "Daten aktualisieren" and the verification, which checks it.
class Users::MissingDataForm
  include ActiveModel::Model

  KEYS = "custom.account.missing_data.errors"
  PLZ_FORMAT = /\A\d{5}\z/
  # The date of birth is one field. It is read as people write it: 27.03.1985, 27.3.1985,
  # 27 3 1985, 27/03/1985, 27031985 from a number pad, and 1985-03-27 as a browser fills it in.
  DATE_DAY_FIRST = [/\A(\d{1,2})[.\/\-\s,]+(\d{1,2})[.\/\-\s,]+(\d{4})\z/, /\A(\d{2})(\d{2})(\d{4})\z/].freeze
  DATE_YEAR_FIRST = /\A(\d{4})-(\d{1,2})-(\d{1,2})\z/
  # Plain text fields with the most they take.
  TEXT_FIELDS = { first_name: 120, last_name: 120, street_name: 120, street_number: 20, city_name: 120 }.freeze
  # "12a" is the house number 12 with the addition a, which the account keeps apart.
  NUMBER_WITH_ADDITION = /\A(\d+)\s*([[:alpha:]].*)\z/

  # The postcode and the date of birth of a verified account were checked with it, and the
  # restrictions of a phase (area, age) rest on them: they change through "Daten
  # aktualisieren", which verifies again, never through this form.
  CHECKED_FIELDS = %i[plz date_of_birth].freeze

  attr_accessor :user, :plz, :birth_date, *TEXT_FIELDS.keys

  # Whether the form may write this field of the account: it is empty and, on a verified
  # account, not one the verification checked.
  def self.fillable?(user, field)
    user.public_send(field).blank? && !(user.verified? && CHECKED_FIELDS.include?(field.to_sym))
  end

  validate :something_given
  validate :plz_format, if: -> { fill?(:plz) && plz.present? }
  validate :birth_date_given, if: -> { fill?(:date_of_birth) && birth_date.present? }

  def save
    return false unless valid?
    return true if user.update(attributes_to_fill)

    user.errors.each { |error| errors.add(:base, error.full_message) }
    false
  end

  # What the account still lacks: only that is taken from the form.
  def fill?(field)
    self.class.fillable?(user, field)
  end

  def date_of_birth
    text = birth_date.to_s.strip
    year_first = text.match(DATE_YEAR_FIRST)
    return Date.new(year_first[1].to_i, year_first[2].to_i, year_first[3].to_i) if year_first

    day_first = DATE_DAY_FIRST.filter_map { |format| text.match(format) }.first
    Date.new(day_first[3].to_i, day_first[2].to_i, day_first[1].to_i) if day_first
  rescue Date::Error
    nil
  end

  private

    def attributes_to_fill
      attributes = text_attributes

      if fill?(:plz) && plz.present?
        attributes[:plz] = plz.strip
        attributes[:geozone_id] = Geozone.find_with_plz(plz.strip)&.id
      end
      attributes[:date_of_birth] = date_of_birth.in_time_zone.to_datetime if fill?(:date_of_birth) && date_of_birth

      attributes
    end

    def text_attributes
      attributes = TEXT_FIELDS.each_with_object({}) do |(field, limit), given|
        text = public_send(field).to_s.squish.first(limit)
        given[field] = text if fill?(field) && text.present?
      end

      split_street_number(attributes)
    end

    def split_street_number(attributes)
      parts = attributes[:street_number].to_s.match(NUMBER_WITH_ADDITION)
      return attributes unless parts && fill?(:street_number_extension)

      attributes.merge(street_number: parts[1], street_number_extension: parts[2])
    end

    def something_given
      errors.add(:base, I18n.t("#{KEYS}.blank")) if attributes_to_fill.empty? && birth_date.blank?
    end

    def plz_format
      errors.add(:plz, I18n.t("#{KEYS}.plz")) unless plz.strip.match?(PLZ_FORMAT)
    end

    def birth_date_given
      date = date_of_birth

      if date.nil? || date > Date.current || date.year < 1900
        errors.add(:date_of_birth, I18n.t("#{KEYS}.date"))
      elsif Age.in_years(date) < User.minimum_required_age
        errors.add(:date_of_birth, I18n.t("verification.residence.new.error_not_allowed_age"))
      end
    end
end
