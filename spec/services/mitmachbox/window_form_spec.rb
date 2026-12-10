require "rails_helper"

describe Mitmachbox::WindowForm do
  around { |example| I18n.with_locale(:de) { example.run } }

  describe "defaults" do
    it "is a weekly window Monday to Friday, 9:00 to 12:00, normal, with today's Berlin date" do
      travel_to Time.utc(2026, 11, 27, 23, 30) do
        form = described_class.new

        expect(form.kind).to eq "weekly"
        expect(form.weekdays).to eq [1, 2, 3, 4, 5]
        expect(form.starts_at_minute).to eq 540
        expect(form.ends_at_minute).to eq 720
        expect(form.interval).to eq "normal"
        expect(form.date).to eq "2026-11-28"
        expect(form.location).to be_nil
        expect(form).to be_valid
      end
    end
  end

  describe "casting" do
    it "reads form strings: weekdays without the hidden blank, minutes as numbers" do
      form = described_class.new(kind: "weekly", weekdays: ["", "3", "1", "3", "9"], starts_at_minute: "60",
                                 ends_at_minute: "75")

      expect(form.weekdays).to eq [1, 3]
      expect(form.starts_at_minute).to eq 60
      expect(form.ends_at_minute).to eq 75
    end
  end

  describe "validations" do
    it "asks for at least one weekday of a weekly window" do
      form = described_class.new(weekdays: [""])

      expect(form).not_to be_valid
      expect(form.errors[:weekdays]).to eq ["Bitte wählen Sie mindestens einen Wochentag."]
    end

    it "ignores the weekdays of a one-off window" do
      form = described_class.new(kind: "once", weekdays: [], date: "2026-12-01")

      expect(form).to be_valid
    end

    it "asks for a date of a one-off window" do
      [nil, "", "31.12.2026", "2026-02-30"].each do |bad|
        form = described_class.new(kind: "once", date: bad)

        expect(form).not_to be_valid
        expect(form.errors[:date]).to eq ["Bitte wählen Sie ein Datum."]
      end
    end

    it "ignores a missing date of a weekly window" do
      expect(described_class.new(date: "")).to be_valid
    end

    it "wants the end after the start" do
      [[600, 600], [600, 540], [nil, 720], [540, nil]].each do |from, to|
        form = described_class.new(starts_at_minute: from, ends_at_minute: to)

        expect(form).not_to be_valid
        expect(form.errors[:ends_at_minute]).to eq ["Das Ende muss nach dem Beginn liegen."]
      end
    end

    it "keeps start and end on the quarter-hour grid of the selects" do
      form = described_class.new(starts_at_minute: 545, ends_at_minute: 1455)

      expect(form).not_to be_valid
      expect(form.errors[:starts_at_minute]).to eq ["Bitte wählen Sie eine Uhrzeit im Viertelstundentakt."]
      expect(form.errors[:ends_at_minute]).to eq ["Bitte wählen Sie eine Uhrzeit im Viertelstundentakt."]
    end

    it "refuses a start of 24:00 and an end of 0:00, which the selects do not offer" do
      form = described_class.new(starts_at_minute: 1440, ends_at_minute: 0)

      expect(form).not_to be_valid
      expect(form.errors[:starts_at_minute]).to eq ["Bitte wählen Sie eine Uhrzeit im Viertelstundentakt."]
      expect(form.errors[:ends_at_minute]).to include "Bitte wählen Sie eine Uhrzeit im Viertelstundentakt."
    end

    it "accepts a window until midnight" do
      expect(described_class.new(starts_at_minute: 1425, ends_at_minute: 1440)).to be_valid
    end

    it "refuses an unknown kind or interval" do
      expect(described_class.new(kind: "daily")).not_to be_valid
      expect(described_class.new(interval: "hourly")).not_to be_valid
    end
  end

  describe "#to_api" do
    it "sends a weekly window with its weekdays and an explicit nil date" do
      form = described_class.new(kind: "weekly", weekdays: [1, 3], date: "2026-12-01", interval: "haeufig")

      expect(form.to_api).to eq(kind: "weekly", weekdays: [1, 3], date: nil, starts_at_minute: 540,
                                ends_at_minute: 720, interval: "haeufig")
    end

    it "sends a one-off window with its date and empty weekdays" do
      form = described_class.new(kind: "once", weekdays: [1, 3], date: "2026-12-01", interval: "live")

      expect(form.to_api).to eq(kind: "once", weekdays: [], date: "2026-12-01", starts_at_minute: 540,
                                ends_at_minute: 720, interval: "live")
    end

    it "leaves the location out of the window body" do
      expect(described_class.new(location: "Rathaus").to_api).not_to have_key(:location)
    end
  end

  describe ".from_window" do
    it "prefills from the platform's window" do
      window = { "id" => 4, "kind" => "once", "weekdays" => [], "date" => "2026-12-01", "starts_at_minute" => 600,
                 "ends_at_minute" => 660, "interval" => "live", "label" => "01.12.2026 10:00–11:00" }

      form = described_class.from_window(window)

      expect(form.kind).to eq "once"
      expect(form.date).to eq "2026-12-01"
      expect(form.starts_at_minute).to eq 600
      expect(form.ends_at_minute).to eq 660
      expect(form.interval).to eq "live"
    end

    it "keeps today's date ready for a weekly window, which has none" do
      window = { "kind" => "weekly", "weekdays" => [6, 7], "date" => nil, "starts_at_minute" => 600,
                 "ends_at_minute" => 660, "interval" => "normal" }

      form = described_class.from_window(window)

      expect(form.weekdays).to eq [6, 7]
      expect(form.date).to eq ActiveSupport::TimeZone["Europe/Berlin"].today.iso8601
    end
  end
end
