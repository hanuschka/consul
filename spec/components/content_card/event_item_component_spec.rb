require "rails_helper"

describe ContentCard::EventItemComponent, type: :component do
  let(:start) { 1.week.from_now.change(hour: 17, min: 0) }

  def key(name, **options)
    I18n.t("custom.content_cards.events.#{name}", **options)
  end

  def long_date(time)
    I18n.l(time.to_date, format: :long)
  end

  def time_row
    page.find(".home-event--details > li", match: :first).text.squish
  end

  it "writes the day once when the event ends on the day it starts" do
    event = create(:projekt_event, datetime: start, end_datetime: start + 2.hours)

    render_inline(ContentCard::EventItemComponent.new(projekt_event: event))

    expect(time_row).to include key("time.same_day", date: long_date(start), from: "17:00", to: "19:00")
    expect(time_row.scan(long_date(start)).size).to eq 1
  end

  it "names both days when the event runs over several days" do
    finish = start + 2.days
    event = create(:projekt_event, datetime: start, end_datetime: finish)

    render_inline(ContentCard::EventItemComponent.new(projekt_event: event))

    expect(time_row).to include key("time.at", date: long_date(start), time: "17:00")
    expect(time_row).to include key("time.at", date: long_date(finish), time: "17:00")
  end

  it "gives only the start when there is no end" do
    event = create(:projekt_event, datetime: start, end_datetime: nil)

    render_inline(ContentCard::EventItemComponent.new(projekt_event: event))

    expect(time_row).to include key("time.at", date: long_date(start), time: "17:00")
  end

  it "heads the row one level below the heading of the tile" do
    event = create(:projekt_event, datetime: start, title: "Walk through the park")

    render_inline(ContentCard::EventItemComponent.new(projekt_event: event))

    expect(page).to have_css("li.home-event h3.home-event--title", text: "Walk through the park")
    expect(page).not_to have_css("li.home-event h2")
  end

  it "says in words what the symbols stand for" do
    event = create(:projekt_event, datetime: start, location: "Town hall")

    render_inline(ContentCard::EventItemComponent.new(projekt_event: event))

    expect(page).to have_css(".home-event--details .show-for-sr", text: key("labels.time"))
    expect(page).to have_css(".home-event--details .show-for-sr", text: key("labels.location"))
    expect(page.all(".home-event i").map { |symbol| symbol["aria-hidden"] }.uniq).to eq ["true"]
    expect(page).to have_css(".home-event--date[aria-hidden='true']")
  end
end
