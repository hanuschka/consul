# The review form's checks, run when the admin asks for the projekt to be
# built. Autosave stores whatever was typed so nothing is lost while the admin
# is still editing; a date range that runs backwards is only refused as the
# range the projekt is built with.
class ProjektImport::ReviewForm
  include ActiveModel::Model

  attr_accessor :name, :starts_at, :ends_at

  validate :ends_at_not_before_starts_at

  def self.from_overlay(overlay)
    new(name: overlay["name"], starts_at: overlay["starts_at"], ends_at: overlay["ends_at"])
  end

  private

    def ends_at_not_before_starts_at
      start_date = parse_date(starts_at)
      end_date = parse_date(ends_at)

      if start_date.blank? || end_date.blank?
        return
      end

      return if end_date >= start_date

      errors.add(:ends_at, :before_starts_at)
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
end
