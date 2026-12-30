# frozen_string_literal: true

# The day of an event as a small calendar sheet: the month above the day. An event over
# several days shows its first and its last day. The sheet is a picture of the date; the
# date stands as text beside it, so the sheet is hidden from screen readers.
class Projekts::ProjektEvents::DateSheetComponent < ApplicationComponent
  attr_reader :projekt_event

  # size: :small beside a line of a list, :large in the head of the page of the event
  def initialize(projekt_event:, size: :small)
    @projekt_event = projekt_event
    @size = size
  end

  def call
    tag.div(class: classes, aria: { hidden: true }) do
      safe_join([tag.span(month_text, class: "dt-date-sheet--month"),
                 tag.span(day_text, class: "dt-date-sheet--day")])
    end
  end

  private

    def classes
      ["dt-date-sheet", "-#{@size}", ("-range" if several_days?)]
    end

    def first_day
      projekt_event.datetime.to_date
    end

    def last_day
      projekt_event.end_datetime&.to_date
    end

    def several_days?
      last_day.present? && last_day != first_day
    end

    def month_text
      months = [first_day, (last_day if several_days?)].compact.map { |day| l(day, format: "%b") }

      months.uniq.join("–")
    end

    def day_text
      [first_day, (last_day if several_days?)].compact.map(&:day).join("–")
    end
end
