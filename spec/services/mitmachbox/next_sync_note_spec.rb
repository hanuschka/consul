require "rails_helper"

describe Mitmachbox::NextSyncNote do
  around { |example| I18n.with_locale(:de) { example.run } }

  # Friday, 27 Nov 2026, 11:00 in Berlin
  let(:now) { Time.utc(2026, 11, 27, 10, 0) }
  let(:hint) { "Sofort geht es, wenn Sie an der Box die Tasten 1 und 3 zehn Sekunden gedrückt halten." }

  describe ".text" do
    it "is nil before the box's first sync" do
      expect(described_class.text(next_sync_by: nil, normal_seconds: 43_200, starts_at: now + 3600, now: now)).to be_nil
    end

    it "is nil for an overdue box when the start is a normal interval or more ahead" do
      text = described_class.text(next_sync_by: "2026-11-27T08:00:00Z", normal_seconds: 43_200,
                                  starts_at: now + 43_200, now: now)
      expect(text).to be_nil
    end

    it "names no time for an overdue box and a start within the normal interval" do
      text = described_class.text(next_sync_by: "2026-11-27T08:00:00Z", normal_seconds: 43_200,
                                  starts_at: now + 3600, now: now)
      expect(text).to eq("Die Box holt den Einsatz beim nächsten Abgleich ab. #{hint}")
    end

    it "names the next sync, rounded up to the quarter hour in Berlin time" do
      text = described_class.text(next_sync_by: "2026-11-28T14:07:00+01:00", normal_seconds: 43_200,
                                  starts_at: Time.utc(2026, 11, 28, 0, 0), now: now)
      expect(text).to eq("Die Box holt den Einsatz spätestens am 28.11. um 14:15 ab. #{hint}")
    end

    it "keeps a full quarter hour" do
      text = described_class.text(next_sync_by: "2026-11-28T14:15:00+01:00", normal_seconds: 43_200,
                                  starts_at: Time.utc(2026, 11, 28, 0, 0), now: now)
      expect(text).to include("am 28.11. um 14:15 ab")
    end

    it "rounds across midnight" do
      text = described_class.text(next_sync_by: "2026-11-28T23:50:00+01:00", normal_seconds: 43_200,
                                  starts_at: Time.utc(2026, 11, 28, 0, 0), now: now)
      expect(text).to include("am 29.11. um 00:00 ab")
    end

    it "is nil when the start is not before the next sync" do
      text = described_class.text(next_sync_by: "2026-11-28T14:07:00+01:00", normal_seconds: 43_200,
                                  starts_at: Time.utc(2026, 11, 28, 14, 0), now: now)
      expect(text).to be_nil
    end

    it "rounds up a next sync just past a full quarter hour, counting its fractions of a second" do
      text = described_class.text(next_sync_by: "2026-11-28T14:15:00.250+01:00", normal_seconds: 43_200,
                                  starts_at: Time.utc(2026, 11, 28, 0, 0), now: now)
      expect(text).to include("am 28.11. um 14:30 ab")
    end

    it "writes the date in the page language" do
      text = I18n.with_locale(:en) do
        described_class.text(next_sync_by: "2026-11-28T14:07:00+01:00", normal_seconds: 43_200,
                             starts_at: Time.utc(2026, 11, 28, 0, 0), now: now)
      end
      expect(text).to start_with("The box picks up the deployment by Nov 28 at 14:15 at the latest.")
    end
  end

  describe ".next_window_start" do
    def window(attrs = {})
      {
        "kind" => "weekly", "date" => nil, "weekdays" => [1, 2, 3, 4, 5],
        "starts_at_minute" => 540, "ends_at_minute" => 720
      }.merge(attrs.stringify_keys)
    end

    it "is the date and start minute of a one-off window, in Berlin time" do
      once = window("kind" => "once", "date" => "2026-12-01", "weekdays" => [])
      expect(described_class.next_window_start(once, now: now)).to eq(Time.utc(2026, 12, 1, 8, 0))
    end

    it "is nil for a one-off window without a date" do
      expect(described_class.next_window_start(window("kind" => "once", "weekdays" => []), now: now)).to be_nil
    end

    it "is now while a weekly window runs" do
      expect(described_class.next_window_start(window, now: now)).to eq(now)
    end

    it "is the start of today when the window starts later today" do
      later = window("weekdays" => [5], "starts_at_minute" => 840, "ends_at_minute" => 960)
      expect(described_class.next_window_start(later, now: now)).to eq(Time.utc(2026, 11, 27, 13, 0))
    end

    it "skips today when the window has ended" do
      ended = window("weekdays" => [5], "starts_at_minute" => 480, "ends_at_minute" => 600)
      expect(described_class.next_window_start(ended, now: now)).to eq(Time.utc(2026, 12, 4, 7, 0))
    end

    it "takes the next day with its weekday" do
      monday = window("weekdays" => [1])
      expect(described_class.next_window_start(monday, now: now)).to eq(Time.utc(2026, 11, 30, 8, 0))
    end

    it "is nil without weekdays" do
      expect(described_class.next_window_start(window("weekdays" => []), now: now)).to be_nil
    end

    it "follows the Berlin clock across the end of the day" do
      late = Time.utc(2026, 11, 27, 22, 30) # Saturday 23:30 in Berlin
      expect(described_class.next_window_start(window, now: late)).to eq(Time.utc(2026, 11, 30, 8, 0))
    end
  end
end
