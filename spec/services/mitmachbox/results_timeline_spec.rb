require "rails_helper"

describe Mitmachbox::ResultsTimeline do
  around { |example| I18n.with_locale(:de) { example.run } }

  let(:daily) { { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 13 + [5] } }
  let(:hourly) do
    [{ "hour" => "2026-11-26T09:00", "count" => 3 }, { "hour" => "2026-11-27T14:00", "count" => 2 }]
  end
  let(:results) { { "responses_total" => 5, "daily" => daily, "hourly" => hourly } }

  def timeline(view: "daily", day: nil, results: self.results)
    described_class.new(results, view: view, day: day)
  end

  describe "daily view" do
    it "has one label and value per day of the window" do
      expect(timeline.labels.size).to eq(14)
      expect(timeline.values).to eq([0] * 13 + [5])
    end

    it "labels days with the weekday and the date" do
      expect(timeline.labels.first).to eq("Sa 14.11.")
      expect(timeline.labels[2]).to eq("Mo 16.11.")
      expect(timeline.labels.last).to eq("Fr 27.11.")
    end

    it "is titled with the window" do
      expect(timeline.title).to eq("14.11. – 27.11.2026 · pro Tag")
    end

    it "averages the answers over the days of the window to one decimal" do
      expect(timeline.average).to eq(0.4)
      expect(timeline.average).to be_a(Float)
    end

    it "has no labels without a daily window" do
      no_daily = timeline(results: results.merge("daily" => nil))

      expect(no_daily.labels).to eq([])
      expect(no_daily.values).to eq([])
      expect(no_daily.average).to be_nil
      expect(no_daily.title).to be_nil
    end

    it "reads an unknown view as daily" do
      expect(timeline(view: "x").labels.size).to eq(14)
    end
  end

  describe "hourly view" do
    it "has 24 hour labels" do
      expect(timeline(view: "hourly").labels).to eq((0..23).map { |hour| "#{hour} Uhr" })
    end

    it "defaults to the last day with answers" do
      hours = timeline(view: "hourly")

      expect(hours.day).to eq(Date.new(2026, 11, 27))
      expect(hours.values.size).to eq(24)
      expect(hours.values[14]).to eq(2)
      expect(hours.values.sum).to eq(2)
    end

    it "shows the given day" do
      hours = timeline(view: "hourly", day: Date.new(2026, 11, 26))

      expect(hours.day).to eq(Date.new(2026, 11, 26))
      expect(hours.values[9]).to eq(3)
      expect(hours.values.sum).to eq(3)
      expect(hours.next_day).to eq(Date.new(2026, 11, 27))
      expect(hours.prev_day).to be_nil
    end

    it "has a previous day but no next day on the last day" do
      hours = timeline(view: "hourly")

      expect(hours.next_day).to be_nil
      expect(hours.prev_day).to eq(Date.new(2026, 11, 26))
    end

    it "falls back to the last day for a day outside the answers" do
      expect(timeline(view: "hourly", day: Date.new(2026, 1, 1)).day).to eq(Date.new(2026, 11, 27))
      expect(timeline(view: "hourly", day: Date.new(2026, 12, 5)).day).to eq(Date.new(2026, 11, 27))
    end

    it "steps through days without answers in between" do
      gap = [{ "hour" => "2026-11-20T10:00", "count" => 1 }, { "hour" => "2026-11-27T10:00", "count" => 1 }]
      hours = timeline(view: "hourly", day: Date.new(2026, 11, 22), results: results.merge("hourly" => gap))

      expect(hours.day).to eq(Date.new(2026, 11, 22))
      expect(hours.values.sum).to eq(0)
      expect(hours.prev_day).to eq(Date.new(2026, 11, 21))
      expect(hours.next_day).to eq(Date.new(2026, 11, 23))
    end

    it "is titled with the day" do
      expect(timeline(view: "hourly").title).to eq("27.11.2026 · pro Stunde")
      expect(timeline(view: "hourly", day: Date.new(2026, 11, 26)).title).to eq("26.11.2026 · pro Stunde")
    end

    it "has no average" do
      expect(timeline(view: "hourly").average).to be_nil
    end

    it "sums entries that fall on the same hour of the day" do
      # Clock change: 2026-10-25 delivers 02:00 twice
      doubled = [
        { "hour" => "2026-10-25T01:00", "count" => 1 },
        { "hour" => "2026-10-25T02:00", "count" => 4 },
        { "hour" => "2026-10-25T02:00", "count" => 3 },
        { "hour" => "2026-10-25T03:00", "count" => 2 }
      ]
      hours = timeline(view: "hourly", results: results.merge("hourly" => doubled))

      expect(hours.day).to eq(Date.new(2026, 10, 25))
      expect(hours.values.size).to eq(24)
      expect(hours.values[1..3]).to eq([1, 7, 2])
      expect(hours.values.sum).to eq(10)
    end

    it "keeps 24 entries on a day with a skipped hour" do
      skipped = [{ "hour" => "2026-03-29T01:00", "count" => 1 }, { "hour" => "2026-03-29T03:00", "count" => 2 }]
      hours = timeline(view: "hourly", results: results.merge("hourly" => skipped))

      expect(hours.values.size).to eq(24)
      expect(hours.values[2]).to eq(0)
      expect(hours.values[3]).to eq(2)
    end

    it "shows 24 empty hours when nothing was answered" do
      hours = timeline(view: "hourly", results: results.merge("hourly" => []))

      expect(hours.day).to be_nil
      expect(hours.values).to eq([0] * 24)
      expect(hours.prev_day).to be_nil
      expect(hours.next_day).to be_nil
      expect(hours.title).to be_nil
    end
  end

  describe "#empty?" do
    it "is true without a daily window and without hourly counts" do
      expect(timeline(results: results.merge("daily" => nil, "hourly" => []))).to be_empty
    end

    it "is false with hourly counts or a daily window" do
      expect(timeline(results: results.merge("daily" => nil))).not_to be_empty
      expect(timeline(results: results.merge("hourly" => []))).not_to be_empty
    end
  end
end
