# frozen_string_literal: true

# The few fields of an account a restriction of a phase asks for (postcode, date of birth),
# filled in where the citizen wants to take part (the window of Polls::GateComponent).
# Only what the account has left empty is written: what is there changes through the
# verification, which checks it.
class Users::MissingDataForm
  include ActiveModel::Model

  KEYS = "custom.account.missing_data.errors"
  PLZ_FORMAT = /\A\d{5}\z/

  attr_accessor :user, :plz, :birth_day, :birth_month, :birth_year

  validate :something_given
  validate :plz_format, if: -> { fill?(:plz) && plz.present? }
  validate :birth_date_given, if: -> { fill?(:date_of_birth) && birth_parts.any?(&:present?) }

  def save
    return false unless valid?

    user.update(attributes_to_fill)
  end

  # What the account still lacks: only that is taken from the form.
  def fill?(field)
    user.public_send(field).blank?
  end

  def birth_date
    return if birth_parts.any?(&:blank?)

    Date.new(birth_year.to_i, birth_month.to_i, birth_day.to_i)
  rescue Date::Error
    nil
  end

  private

    def birth_parts
      [birth_day, birth_month, birth_year]
    end

    def attributes_to_fill
      attributes = {}

      if fill?(:plz) && plz.present?
        attributes[:plz] = plz.strip
        attributes[:geozone_id] = Geozone.find_with_plz(plz.strip)&.id
      end
      attributes[:date_of_birth] = birth_date.in_time_zone.to_datetime if fill?(:date_of_birth) && birth_date

      attributes
    end

    def something_given
      errors.add(:base, I18n.t("#{KEYS}.blank")) if attributes_to_fill.empty? && errors.empty? && birth_parts.none?(&:present?)
    end

    def plz_format
      errors.add(:plz, I18n.t("#{KEYS}.plz")) unless plz.strip.match?(PLZ_FORMAT)
    end

    def birth_date_given
      date = birth_date

      if date.nil? || date > Date.current || date.year < 1900
        errors.add(:date_of_birth, I18n.t("#{KEYS}.date"))
      elsif Age.in_years(date) < User.minimum_required_age
        errors.add(:date_of_birth, I18n.t("verification.residence.new.error_not_allowed_age"))
      end
    end
end
