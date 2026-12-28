# Form object of one time window of a box's deployment (the platform's
# DeploymentWindow): kind, the date or weekdays that go with it, a start and
# end minute on the quarter-hour grid (Berlin wall clock) and a sync interval.
# It carries the location too, which only picks the deployment on create and
# is not part of the window body.
class Mitmachbox::WindowForm
  include ActiveModel::Model

  KINDS = %w[weekly once].freeze
  INTERVALS = %w[live haeufig normal].freeze
  WEEKDAYS = (1..7).to_a.freeze
  START_MINUTES = (0..1425).step(15).to_a.freeze
  END_MINUTES = (15..1440).step(15).to_a.freeze
  I18N_SCOPE = "adm.projekts.mitmachbox.boxes.window_form.errors".freeze

  attr_reader :kind, :date, :weekdays, :starts_at_minute, :ends_at_minute, :interval
  attr_accessor :location

  validates :kind, inclusion: { in: KINDS }
  validates :interval, inclusion: { in: INTERVALS }
  validate :weekdays_present, if: :weekly?
  validate :date_present, if: :once?
  validate :end_after_start
  validate :minutes_on_grid

  # The defaults of a new window: Monday to Friday, 9:00 to 12:00, normal.
  def initialize(attributes = {})
    attributes = attributes.to_h.symbolize_keys
    self.kind = attributes.fetch(:kind, "weekly")
    self.date = attributes.fetch(:date) { Mitmachbox.time_zone.today.iso8601 }
    self.weekdays = attributes.fetch(:weekdays, [1, 2, 3, 4, 5])
    self.starts_at_minute = attributes.fetch(:starts_at_minute, 540)
    self.ends_at_minute = attributes.fetch(:ends_at_minute, 720)
    self.interval = attributes.fetch(:interval, "normal")
    self.location = attributes[:location]
  end

  # Prefills the form from a window of the platform's API (a weekly window
  # has no date: today's stays ready for a switch to once).
  def self.from_window(window)
    attributes = window.slice("kind", "date", "weekdays", "starts_at_minute", "ends_at_minute", "interval").symbolize_keys
    new(attributes.merge(date: attributes[:date].presence || Mitmachbox.time_zone.today.iso8601))
  end

  def kind=(value)
    @kind = value.to_s
  end

  def interval=(value)
    @interval = value.to_s
  end

  def date=(value)
    @date = value.to_s.strip.presence
  end

  # Checkbox values arrive as strings, with an empty one from the hidden field.
  def weekdays=(value)
    days = Array(value).filter_map { |day| Integer(day, exception: false) }
    @weekdays = days.select { |day| WEEKDAYS.include?(day) }.uniq.sort
  end

  def starts_at_minute=(value)
    @starts_at_minute = Integer(value, exception: false)
  end

  def ends_at_minute=(value)
    @ends_at_minute = Integer(value, exception: false)
  end

  def weekly?
    kind == "weekly"
  end

  def once?
    kind == "once"
  end

  # The window body for create and update. The other kind's field is cleared
  # explicitly (the platform refuses a weekly window with a date and a
  # one-off window with weekdays, and an update merges rather than replaces).
  def to_api
    {
      kind: kind,
      weekdays: weekly? ? weekdays : [],
      date: once? ? date : nil,
      starts_at_minute: starts_at_minute,
      ends_at_minute: ends_at_minute,
      interval: interval
    }
  end

  private

    def weekdays_present
      errors.add(:weekdays, I18n.t("#{I18N_SCOPE}.weekdays")) if weekdays.empty?
    end

    def date_present
      errors.add(:date, I18n.t("#{I18N_SCOPE}.date")) unless valid_date?
    end

    def valid_date?
      date.present? && Date.iso8601(date).present?
    rescue Date::Error
      false
    end

    # The selects offer only the quarter-hour grid; another value comes from
    # a crafted request. A missing value is the end-after-start check's.
    def minutes_on_grid
      if starts_at_minute && !START_MINUTES.include?(starts_at_minute)
        errors.add(:starts_at_minute, I18n.t("#{I18N_SCOPE}.grid"))
      end
      return if ends_at_minute.nil? || END_MINUTES.include?(ends_at_minute)

      errors.add(:ends_at_minute, I18n.t("#{I18N_SCOPE}.grid"))
    end

    def end_after_start
      return if starts_at_minute && ends_at_minute && ends_at_minute > starts_at_minute

      errors.add(:ends_at_minute, I18n.t("#{I18N_SCOPE}.end_after_start"))
    end
end
