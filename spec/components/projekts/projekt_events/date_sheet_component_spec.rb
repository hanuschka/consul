require "rails_helper"

describe Projekts::ProjektEvents::DateSheetComponent, type: :component do
  let(:start) { Time.zone.local(2027, 1, 14, 18) }

  def month(time)
    I18n.l(time.to_date, format: "%b")
  end

  it "shows the month above the day and hides the sheet from screen readers" do
    event = create(:projekt_event, datetime: start)

    render_inline(described_class.new(projekt_event: event))

    expect(page).to have_css(".dt-date-sheet.-small[aria-hidden='true']")
    expect(page.find(".dt-date-sheet--month").text).to eq month(start)
    expect(page.find(".dt-date-sheet--day").text).to eq "14"
  end

  it "shows one day for an event that ends on the day it starts" do
    event = create(:projekt_event, datetime: start, end_datetime: start + 2.hours)

    render_inline(described_class.new(projekt_event: event))

    expect(page).not_to have_css(".dt-date-sheet.-range")
    expect(page.find(".dt-date-sheet--day").text).to eq "14"
  end

  it "shows the first and the last day of an event over several days" do
    event = create(:projekt_event, datetime: start, end_datetime: start + 2.days)

    render_inline(described_class.new(projekt_event: event, size: :large))

    expect(page).to have_css(".dt-date-sheet.-large.-range")
    expect(page.find(".dt-date-sheet--month").text).to eq month(start)
    expect(page.find(".dt-date-sheet--day").text).to eq "14–16"
  end

  it "names both months where the event runs into the next one" do
    finish = Time.zone.local(2027, 2, 2, 18)
    event = create(:projekt_event, datetime: Time.zone.local(2027, 1, 30, 18), end_datetime: finish)

    render_inline(described_class.new(projekt_event: event))

    expect(page.find(".dt-date-sheet--month").text).to eq "#{month(start)}–#{month(finish)}"
    expect(page.find(".dt-date-sheet--day").text).to eq "30–2"
  end
end
