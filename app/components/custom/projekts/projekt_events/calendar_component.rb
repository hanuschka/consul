# frozen_string_literal: true

# The events of one month as a calendar: a real table with the weekdays as column heads.
# A day with events is a link that shows its events below the table in their short form
# (ShortListComponent); a script does that without loading the page anew. Wide, a day
# names up to two events and counts the rest; narrow, it shows a dot for each.
# An event over several days runs through them as a bar.
class Projekts::ProjektEvents::CalendarComponent < ApplicationComponent
  MAX_ENTRIES = 2
  MAX_DOTS = 3
  DAYS_ID = "dt-calendar-days"

  # projekt_events: every event the list would show; the month and the day come from the
  # address (month "2027-01", day "2027-01-14") and fall back to what is coming.
  def initialize(projekt_events:, month: nil, day: nil)
    @scope = projekt_events
    @month_param = month
    @day_param = day
  end

  def month
    @month ||= parsed_month || default_month
  end

  def days_with_events
    events_by_day.keys.sort
  end

  def selected_day
    return @selected_day if defined?(@selected_day)

    asked = parse_date(@day_param)
    @selected_day =
      if asked && events_by_day.key?(asked)
        asked
      else
        days_with_events.find { |day| day >= today } || days_with_events.first
      end
  end

  private

    def today
      @today ||= Time.zone.today
    end

    def parsed_month
      date = Date.strptime(@month_param.to_s, "%Y-%m")
      date if date.year.between?(2000, 2100)
    rescue ArgumentError
      nil
    end

    def parse_date(text)
      Date.iso8601(text.to_s)
    rescue ArgumentError
      nil
    end

    # The month of what comes next; with nothing coming that of the last event.
    def default_month
      coming = @scope.where("COALESCE(projekt_events.end_datetime, projekt_events.datetime) >= ?", Time.current)
                     .reorder("projekt_events.datetime ASC").first
      day =
        if coming
          [coming.datetime.to_date, today].max
        else
          @scope.reorder("projekt_events.datetime DESC").first&.datetime&.to_date || today
        end
      day.beginning_of_month
    end

    def month_start
      month.beginning_of_month.in_time_zone.beginning_of_day
    end

    def month_end
      month.end_of_month.in_time_zone.end_of_day
    end

    def events
      @events ||=
        @scope.where("projekt_events.datetime <= ?", month_end)
              .where("COALESCE(projekt_events.end_datetime, projekt_events.datetime) >= ?", month_start)
              .reorder("projekt_events.datetime ASC")
              .to_a
    end

    # Each day of the month with the events on it; those over several days first, so that
    # their bars keep to one line where they can.
    def events_by_day
      @events_by_day ||= events.each_with_object(Hash.new { |hash, day| hash[day] = [] }) do |event, days|
        first = [first_day(event), month].max
        last = [last_day(event), month.end_of_month].min
        (first..last).each { |day| days[day] << event }
      end.transform_values do |list|
        list.sort_by { |event| [several_days?(event) ? 0 : 1, event.datetime] }
      end
    end

    def events_on(day)
      events_by_day.fetch(day, [])
    end

    def first_day(event)
      event.datetime.to_date
    end

    def last_day(event)
      (event.end_datetime || event.datetime).to_date
    end

    def several_days?(event)
      last_day(event) > first_day(event)
    end

    def weeks
      (month.beginning_of_week(:monday)..month.end_of_month.end_of_week(:monday)).each_slice(7).to_a
    end

    # Monday first.
    def weekday_names
      names = t("date.day_names")
      abbreviations = t("date.abbr_day_names")
      names.zip(abbreviations).rotate(1)
    end

    def in_month?(day)
      day.month == month.month
    end

    def cell_classes(day)
      ["dt-calendar--cell",
       ("-outside" unless in_month?(day)),
       ("-today" if day == today),
       ("-selected" if day == selected_day),
       ("-has-events" if in_month?(day) && events_on(day).any?)]
    end

    # An event on a day: the time in front of its title. A bar of an event over several
    # days begins, goes on or ends on this day; its title stands where the bar begins and
    # again at the start of a week, and runs over the whole bar up to the end of the week.
    # Pointed at, the entry shows the full title.
    def entry(event, day)
      classes = ["dt-calendar--entry"]
      classes << "-past" if last_day(event) < today
      time = event.datetime.strftime("%H:%M")
      full_title = "#{time} #{event.title}"

      unless several_days?(event)
        text = safe_join([tag.small(time, class: "dt-calendar--time"), " ", event.title])
        return tag.span(text, class: classes, title: full_title)
      end

      classes << "-bar"
      classes << "-starts" if day == first_day(event)
      classes << "-ends" if day == last_day(event)
      return tag.span(" ", class: classes) unless day == first_day(event) || day.monday? || day == month

      label = tag.span(event.title, class: "dt-calendar--label",
                                    style: "--dt-calendar-days: #{bar_days(event, day)}")
      tag.span(label, class: classes, title: full_title)
    end

    # On how many days of this week and month the bar runs on from this day.
    def bar_days(event, day)
      last = [last_day(event), day.end_of_week(:monday), month.end_of_month].min
      (last - day).to_i + 1
    end

    def day_label(day)
      t("custom.projekt_events.calendar.day_label", count: events_on(day).size, date: day_title(day))
    end

    def day_title(day)
      l(day, format: t("custom.projekt_events.calendar.day_format"))
    end

    def day_id(day)
      "dt-calendar-day-#{day.iso8601}"
    end

    # The same page (the list of all events or that of a landing page) with month and day.
    def day_url(day)
      "#{helpers.request.path}?#{{ month: month_param(month), day: day.iso8601 }.to_query}##{DAYS_ID}"
    end

    def month_url(date)
      "#{helpers.request.path}?#{{ month: month_param(date) }.to_query}"
    end

    def month_param(date)
      date.strftime("%Y-%m")
    end

    def month_name(date)
      l(date, format: "%B %Y")
    end

    def previous_month
      month.prev_month
    end

    def next_month
      month.next_month
    end

    # Where a month is empty: the next month that has an event.
    def next_month_with_events
      @next_month_with_events ||=
        @scope.where("projekt_events.datetime > ?", month_end)
              .reorder("projekt_events.datetime ASC").first&.datetime&.to_date&.beginning_of_month
    end
end
