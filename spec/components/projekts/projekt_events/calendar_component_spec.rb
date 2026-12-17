require "rails_helper"

describe Projekts::ProjektEvents::CalendarComponent, type: :component do
  let(:month) { 2.months.from_now.to_date.beginning_of_month }

  def at(day, hour = 18)
    Time.zone.local(month.year, month.month, day, hour)
  end

  def render_calendar(**options)
    render_inline(Projekts::ProjektEvents::CalendarComponent.new(
                    projekt_events: ProjektEvent.all, month: month.strftime("%Y-%m"), **options
                  ))
  end

  def day_link(day)
    page.find("a[data-dt-calendar-day='dt-calendar-day-#{month.change(day: day).iso8601}']")
  end

  it "is a table with the weekdays as column heads, Monday first" do
    render_calendar

    heads = page.all(".dt-calendar--grid thead th[scope='col'] abbr").map { |abbr| abbr["title"] }
    expect(heads).to eq I18n.t("date.day_names").rotate(1)
    expect(page).to have_css("h2#dt-calendar-title", text: I18n.l(month, format: "%B %Y"))
    expect(page).to have_css("table[aria-labelledby='dt-calendar-title']")
  end

  it "makes a link of each day with events and names their number" do
    create(:projekt_event, datetime: at(14), title: "Walk through the park")

    render_calendar

    link = day_link(14)
    expect(link["aria-label"]).to include I18n.t("custom.projekt_events.calendar.day_label", count: 1,
                                                  date: I18n.l(month.change(day: 14), format: I18n.t("custom.projekt_events.calendar.day_format")))
    expect(link).to have_css(".dt-calendar--entry", text: "Walk through the park")
    expect(page).to have_css("a[data-dt-calendar-day]", count: 1)
  end

  it "names two events in a day and counts the rest" do
    create(:projekt_event, datetime: at(14, 10), title: "Office hours")
    create(:projekt_event, datetime: at(14, 15), title: "Workshop for children")
    create(:projekt_event, datetime: at(14, 17), title: "Walk through the park")

    render_calendar

    expect(day_link(14)).to have_css(".dt-calendar--entry", count: 2)
    expect(day_link(14)).to have_css(".dt-calendar--more",
                                     text: I18n.t("custom.projekt_events.calendar.more", count: 1))
    expect(day_link(14)).to have_css(".dt-calendar--dots i", count: 3)
  end

  it "runs an event over several days through them as a bar" do
    create(:projekt_event, datetime: at(4, 10), end_datetime: at(7, 16), title: "Week in the park")

    render_calendar

    expect(day_link(4)).to have_css(".dt-calendar--entry.-bar.-starts", text: "Week in the park")
    expect(day_link(5)).to have_css(".dt-calendar--entry.-bar:not(.-starts):not(.-ends)")
    expect(day_link(7)).to have_css(".dt-calendar--entry.-bar.-ends")
  end

  it "puts the time in front of a title and shows the full title to who points at it" do
    create(:projekt_event, datetime: at(14, 9), title: "Planting trees in the south meadow")

    render_calendar

    entry = day_link(14).find(".dt-calendar--entry")
    expect(entry).to have_css("small.dt-calendar--time", text: "09:00")
    expect(entry["title"]).to eq "09:00 Planting trees in the south meadow"
  end

  it "lets the title of a bar run over its days up to the end of the week" do
    monday = (month + 7.days).beginning_of_week(:monday)
    create(:projekt_event, datetime: at(monday.day + 2, 10), end_datetime: at(monday.day + 9, 16),
                           title: "Week in the park")

    render_calendar

    first = day_link(monday.day + 2).find(".dt-calendar--entry.-starts")
    expect(first).to have_css(".dt-calendar--label[style='--dt-calendar-days: 5']", text: "Week in the park")
    expect(first["title"]).to eq "10:00 Week in the park"
    expect(day_link(monday.day + 7).find(".dt-calendar--entry")).to have_css(
      ".dt-calendar--label[style='--dt-calendar-days: 3']"
    )
    expect(day_link(monday.day + 3)).not_to have_css(".dt-calendar--label")
  end

  it "shows the events of the chosen day below the table in their short form" do
    create(:projekt_event, datetime: at(14), title: "Walk through the park")
    create(:projekt_event, datetime: at(21), title: "Planning workshop")

    render_calendar(day: month.change(day: 21).iso8601)

    expect(day_link(21)["aria-current"]).to eq "true"
    expect(day_link(14)["aria-current"]).to be_nil
    shown = page.find(".dt-calendar--daylist:not([hidden])")
    expect(shown).to have_css("h3", text: I18n.l(month.change(day: 21),
                                                format: I18n.t("custom.projekt_events.calendar.day_format")))
    expect(shown).to have_css("li.dt-event-short h4", text: "Planning workshop")
    expect(page).to have_css(".dt-calendar--daylist[hidden]", visible: :all, count: 1)
  end

  it "says when a month has no events and leads to the next one that has" do
    later = month.next_month.next_month
    create(:projekt_event, datetime: Time.zone.local(later.year, later.month, 5, 18))

    render_calendar

    expect(page).to have_css(".dt-calendar--empty",
                             text: I18n.t("custom.projekt_events.calendar.empty", month: I18n.l(month, format: "%B %Y")))
    expect(page).to have_link(I18n.t("custom.projekt_events.calendar.next_with_events",
                                     month: I18n.l(later, format: "%B %Y")))
  end

  it "opens on the month of what comes next" do
    create(:projekt_event, datetime: at(14))

    render_inline(Projekts::ProjektEvents::CalendarComponent.new(projekt_events: ProjektEvent.all))

    expect(page).to have_css("h2#dt-calendar-title", text: I18n.l(month, format: "%B %Y"))
  end

  it "ignores a month it cannot read" do
    create(:projekt_event, datetime: at(14))

    render_inline(Projekts::ProjektEvents::CalendarComponent.new(projekt_events: ProjektEvent.all, month: "x"))

    expect(page).to have_css("h2#dt-calendar-title", text: I18n.l(month, format: "%B %Y"))
  end
end
