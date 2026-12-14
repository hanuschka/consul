require "rails_helper"

describe Projekts::ProjektEvents::ShortItemComponent, type: :component do
  let(:start) { 1.week.from_now.change(hour: 17, min: 0) }

  def weekday(time)
    I18n.l(time.to_date, format: "%a")
  end

  def long_date(time)
    I18n.l(time.to_date, format: I18n.t("custom.projekt_events.date_format"))
  end

  def render_event(event, **options)
    render_inline(Projekts::ProjektEvents::ShortItemComponent.new(projekt_event: event, **options))
  end

  def seen_time
    page.find(".dt-event-short--when > span[aria-hidden='true']", match: :first).text.squish
  end

  def read_time
    page.find(".dt-event-short--when > .show-for-sr", match: :first).text.squish
  end

  it "shows weekday and time beside the sheet and reads the full date out" do
    event = create(:projekt_event, datetime: start, end_datetime: start + 2.hours)

    render_event(event)

    expect(seen_time).to eq I18n.t("custom.projekt_events.short.same_day",
                                   weekday: weekday(start), from: "17:00", to: "19:00")
    expect(read_time).to include long_date(start)
    expect(page).to have_css(".dt-date-sheet[aria-hidden='true']")
  end

  it "names the first and the last day when the event runs over several days" do
    finish = start + 2.days
    event = create(:projekt_event, datetime: start, end_datetime: finish)

    render_event(event)

    expect(seen_time).to eq I18n.t("custom.projekt_events.short.range",
                                   from_weekday: weekday(start), from: "17:00",
                                   to_weekday: weekday(finish), to: "17:00")
    expect(read_time).to include long_date(start)
    expect(read_time).to include long_date(finish)
  end

  it "gives only the start when there is no end" do
    event = create(:projekt_event, datetime: start, end_datetime: nil)

    render_event(event)

    expect(seen_time).to eq I18n.t("custom.projekt_events.short.at", weekday: weekday(start), time: "17:00")
  end

  it "links the title to the page of the event at the level it is given" do
    event = create(:projekt_event, datetime: start, title: "Walk through the park")

    render_event(event, heading_level: 4)

    expect(page).to have_css("li.dt-event-short h4 a[href='/events/#{event.id}']",
                             text: "Walk through the park")
    expect(page).not_to have_css("li.dt-event-short h3")
  end

  it "names the place in words for screen readers" do
    event = create(:projekt_event, datetime: start, location: "Town hall")

    render_event(event)

    expect(page).to have_css(".dt-event-short--place", text: "Town hall")
    expect(page).to have_css(".dt-event-short--place .show-for-sr",
                             text: I18n.t("custom.projekt_events.show.facts.where"))
    expect(page.all(".dt-event-short i").map { |symbol| symbol["aria-hidden"] }.uniq).to eq ["true"]
  end

  it "shows where the event stands" do
    event = create(:projekt_event, datetime: start, registration_enabled: true, max_attendees: 12)

    render_event(event)

    expect(page).to have_css(".dt-event-short--status .dt-event-status[data-kind='spots']",
                             text: I18n.t("custom.projekt_events.status.spots", count: 12))
  end

  it "marks an event that is over" do
    event = create(:projekt_event, datetime: 3.weeks.ago, end_datetime: 3.weeks.ago + 2.hours)

    render_event(event)

    expect(page).to have_css("li.dt-event-short.-past")
    expect(page).to have_css(".dt-event-status[data-kind='past']")
  end

  it "has no chip for an event without registration" do
    event = create(:projekt_event, datetime: start, registration_enabled: false)

    render_event(event)

    expect(page).not_to have_css(".dt-event-short--status")
  end
end

describe Projekts::ProjektEvents::ShortListComponent, type: :component do
  it "renders nothing without events" do
    render_inline(Projekts::ProjektEvents::ShortListComponent.new(projekt_events: []))

    expect(page).not_to have_css("ul")
  end

  it "puts the events in one list" do
    events = create_list(:projekt_event, 2, datetime: 1.week.from_now)

    render_inline(Projekts::ProjektEvents::ShortListComponent.new(projekt_events: events))

    expect(page).to have_css("ul.dt-event-shorts > li.dt-event-short", count: 2)
  end
end
