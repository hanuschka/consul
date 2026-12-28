require "rails_helper"

describe ProjektTemplate::Schedule do
  let(:template) { ProjektTemplate.find("kommunale_waermeplanung") }

  def schedule(starts_on, ends_on, **options)
    described_class.new(
      template: template, starts_on: Date.iso8601(starts_on), ends_on: Date.iso8601(ends_on), **options
    )
  end

  it "gives back the dates of the template for its own period" do
    dates = schedule("2026-12-17", "2027-06-30")

    expect(dates.phase_period("survey")).to eq Date.new(2026, 12, 17)..Date.new(2027, 2, 21)
    expect(dates.phase_period("statement")).to eq Date.new(2027, 4, 12)..Date.new(2027, 5, 24)
    expect(dates.event_date("events", 1)).to eq Date.new(2027, 2, 10)
    expect(dates.phase_period("events")).to be_nil
    expect(dates.too_short_phases).to be_empty
  end

  it "never shortens the statement phase below one month and 30 days while the projekt has room" do
    (32..200).step(7) do |days|
      dates = schedule("2027-01-31", (Date.new(2027, 1, 31) + days).iso8601)
      period = dates.phase_period("statement")

      expect(period.end).to be >= period.begin + 1.month
      expect(period.end - period.begin).to be >= 30
      expect(period.begin).to be >= dates.starts_on
      expect(period.end).to be <= dates.ends_on
      expect(dates.too_short_phases).to be_empty
    end
  end

  it "says so when the projekt is too short for the statement phase" do
    dates = schedule("2027-03-01", "2027-03-20")

    expect(dates.phase_period("statement")).to eq Date.new(2027, 3, 1)..Date.new(2027, 3, 20)
    expect(dates.too_short_phases).to eq ["statement"]
    expect(schedule("2027-03-01", "2027-03-20", removed_phases: ["statement"]).too_short_phases).to be_empty
  end

  it "says so when the admin shortened the statement phase" do
    overrides = { "statement" => { "start_date" => "2027-04-01", "end_date" => "2027-04-20" }}

    expect(schedule("2027-01-01", "2027-06-30", overrides: overrides).too_short_phases).to eq ["statement"]
  end

  it "moves the milestones that stand for a phase along with it" do
    overrides = { "statement" => { "start_date" => "2027-05-03", "end_date" => "2027-06-29" }}
    dates = schedule("2027-01-01", "2027-06-30", overrides: overrides)

    expect(dates.milestone_date("timeline", 4)).to eq Date.new(2027, 5, 3)
    expect(dates.milestone_date("timeline", 5)).to be >= Date.new(2027, 6, 29)
  end

  it "keeps the event off the weekend and its duration when the time changes" do
    dates = schedule("2027-03-01", "2027-06-30", overrides: { "events.1" => { "start_time" => "17:00" }})

    expect(dates.event_date("events", 1)).not_to be_on_weekend
    expect(dates.event_period("events", 1).map { |time| time.strftime("%H:%M") }).to eq ["17:00", "19:00"]
  end

  it "knows the values the marks stand for" do
    dates = schedule("2026-12-17", "2027-06-30")

    expect(dates.value("survey.end")).to eq "21.02.2027"
    expect(dates.value("survey.start_short")).to eq "17.12."
    expect(dates.value("events.time")).to eq "18:30"
    expect(dates.value("timeline.3.month")).to eq "Februar 2027"
    expect(dates.value("statement.id")).to eq "5"
    expect(dates.value("unknown.end")).to be_nil
  end
end
