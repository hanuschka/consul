require "rails_helper"

describe Mitmachbox::ScheduleEstimate do
  # Friday, 27 Nov 2026, 11:00 in Berlin
  let(:now) { Time.utc(2026, 11, 27, 10, 0) }
  let(:normal) { 43_200 }

  def window(attrs = {})
    {
      "id" => 1, "kind" => "weekly", "date" => nil, "weekdays" => [1, 2, 3, 4, 5],
      "starts_at_minute" => 540, "ends_at_minute" => 720, "interval" => "haeufig"
    }.merge(attrs.stringify_keys)
  end

  def deployment(windows, attrs = {})
    { "starts_at" => "2026-11-01T08:00:00Z", "ends_at" => nil, "windows" => windows }.merge(attrs.stringify_keys)
  end

  describe ".window_mb" do
    it "counts interval x duration x weekdays at 6 KB per sync" do
      # 12 syncs a day x 5 weekdays x 365.25 / 12 / 7 days x 6 KB, the platform's formula
      expect(described_class.window_mb(window, normal_seconds: normal, now: now)).to be_within(0.0001).of(1.5654)
    end

    it "uses the normal seconds of the box for the normal interval" do
      long = described_class.window_mb(window("interval" => "normal"), normal_seconds: 43_200, now: now)
      short = described_class.window_mb(window("interval" => "normal"), normal_seconds: 7200, now: now)
      expect(short / long).to be_within(0.0001).of(6)
    end

    it "counts a one-off window on its day only" do
      once = window("kind" => "once", "date" => "2026-12-01", "weekdays" => [], "interval" => "live")
      # 180 syncs x 6 KB
      expect(described_class.window_mb(once, normal_seconds: normal, now: now)).to be_within(0.0001).of(1.08)
    end

    it "is nil for a one-off window of a past day" do
      once = window("kind" => "once", "date" => "2026-11-26", "weekdays" => [])
      expect(described_class.window_mb(once, normal_seconds: normal, now: now)).to be_nil
    end

    it "still counts a one-off window of today" do
      once = window("kind" => "once", "date" => "2026-11-27", "weekdays" => [])
      expect(described_class.window_mb(once, normal_seconds: normal, now: now)).not_to be_nil
    end
  end

  describe ".plan" do
    it "counts only the baseline for a box without windows" do
      # 2 syncs a day x 6 KB, scaled to December (31 days), the larger month
      result = described_class.plan(deployments: [], normal_seconds: normal, now: now)
      expect(result[:total_mb]).to be_within(0.0001).of(0.372)
      expect(result[:baseline_mb]).to be_within(0.0001).of(0.372)
      expect(result[:over_budget]).to be(false)
    end

    it "counts the baseline of the minutes outside the windows" do
      result = described_class.plan(deployments: [deployment([window])], normal_seconds: normal, now: now)
      # December part: 19 weekdays x 72 KB of window plus 19 x 10.5 + 7 x 12 KB of baseline over 26 days, x 31 / 26
      expect(result[:total_mb]).to be_within(0.001).of(1.9691)
      expect(result[:baseline_mb]).to be_within(0.001).of(0.338)
      expect(result[:over_budget]).to be(false)
    end

    it "is over budget for a live window of 8 hours on every weekday" do
      live = window("weekdays" => [1, 2, 3, 4, 5, 6, 7], "starts_at_minute" => 480, "ends_at_minute" => 960, "interval" => "live")
      result = described_class.plan(deployments: [deployment([live])], normal_seconds: normal, now: now)
      expect(result[:total_mb]).to be > 4
      expect(result[:over_budget]).to be(true)
    end

    it "never adds up successive deployments" do
      # The first ends on Saturday 5 Dec, the second starts on Monday 7 Dec (Berlin): together they cover
      # every weekday of the horizon exactly once, like one open-ended deployment with the same window.
      first = deployment([window], "ends_at" => "2026-12-05T22:00:00Z")
      second = deployment([window], "starts_at" => "2026-12-06T23:00:00Z")
      single = described_class.plan(deployments: [deployment([window])], normal_seconds: normal, now: now)
      both = described_class.plan(deployments: [first, second], normal_seconds: normal, now: now)
      summed = described_class.plan(deployments: [deployment([window]), deployment([window])], normal_seconds: normal,
                                    now: now)

      expect(both[:total_mb]).to be_within(0.0001).of(single[:total_mb])
      expect(both[:baseline_mb]).to be_within(0.0001).of(single[:baseline_mb])
      # Two deployments over the same days do add up, so the equality above is not vacuous.
      expect(summed[:total_mb] - single[:total_mb]).to be > 1
    end

    it "copes with a weekly window without weekdays" do
      result = described_class.plan(deployments: [deployment([window("weekdays" => nil)])], normal_seconds: normal,
                                    now: now)
      expect(result[:total_mb]).to be_within(0.0001).of(0.372)
    end

    it "ignores the windows of a deployment whose period has not started" do
      later = deployment([window], "starts_at" => "2027-03-01T08:00:00Z")
      result = described_class.plan(deployments: [later], normal_seconds: normal, now: now)
      expect(result[:total_mb]).to be_within(0.0001).of(0.372)
    end

    it "counts a one-off window on its day only" do
      once = window("kind" => "once", "date" => "2026-12-02", "weekdays" => [], "interval" => "live",
                    "starts_at_minute" => 0, "ends_at_minute" => 60)
      result = described_class.plan(deployments: [deployment([once])], normal_seconds: normal, now: now)
      # 60 live syncs (360 KB) plus the baseline of 23 hours on that day, scaled from 26 to 31 days
      december = ((360 + (1380 * 60.0 / 43_200 * 6) + (25 * 12)) * 31 / 26) / 1000
      expect(result[:total_mb]).to be_within(0.001).of(december)
    end
  end
end
