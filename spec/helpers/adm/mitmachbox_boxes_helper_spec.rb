require "rails_helper"

describe Adm::MitmachboxBoxesHelper do
  around { |example| I18n.with_locale(:de) { example.run } }

  let(:now) { Time.utc(2026, 11, 27, 10, 0) } # Friday 11:00 in Berlin

  describe "#mitmachbox_battery_text" do
    it "shows the percent of a charged box without a warning" do
      html = helper.mitmachbox_battery_text({ "battery_percent" => 78 }, nil)
      expect(html).to eq("78 %")
    end

    it "shows a box below 20 % in danger style with the charge request" do
      html = helper.mitmachbox_battery_text({ "battery_percent" => 19 }, nil)
      expect(html).to be_html_safe
      expect(html).to include("kern-badge--danger")
      expect(html).to include("19 % · bitte laden")
    end

    it "shows a dash without a reading" do
      expect(helper.mitmachbox_battery_text({ "battery_percent" => nil }, nil)).to eq("–")
    end

    it "caps a reading above 100 %" do
      expect(helper.mitmachbox_battery_text({ "battery_percent" => 104 }, nil)).to eq("100 %")
    end

    it "adds the forecast line" do
      html = helper.mitmachbox_battery_text({ "battery_percent" => 78 }, 115)
      expect(html).to include("78 %")
      expect(html).to include("reicht ca. 115 Tage")
    end

    it "says 1 day in the singular" do
      expect(helper.mitmachbox_battery_text({ "battery_percent" => 78 }, 1)).to include("reicht ca. 1 Tag<")
    end

    it "says more than 6 months above 180 days" do
      expect(helper.mitmachbox_battery_text({ "battery_percent" => 78 }, 181)).to include("reicht mehr als 6 Monate")
      expect(helper.mitmachbox_battery_text({ "battery_percent" => 78 }, 180)).to include("reicht ca. 180 Tage")
    end
  end

  describe "#mitmachbox_firmware_text" do
    def device(version, state: "idle", target: nil)
      { "firmware_version" => version, "firmware_update" => { "state" => state, "target_version" => target } }
    end

    it "names the version" do
      expect(helper.mitmachbox_firmware_text(device("2.6.0"))).to eq("Firmware 2.6.0")
    end

    it "marks an older version without a version number" do
      expect(helper.mitmachbox_firmware_text(device(nil))).to eq("Firmware: ältere Version ohne Versionsangabe")
    end

    it "says the update waits while idle or offered with a target" do
      %w[idle offered].each do |state|
        expect(helper.mitmachbox_firmware_text(device("2.5.0", state: state, target: "2.6.0")))
          .to eq("Firmware 2.5.0 · Update wartet")
      end
    end

    it "says the update is being installed while downloading" do
      expect(helper.mitmachbox_firmware_text(device("2.5.0", state: "downloading", target: "2.6.0")))
        .to eq("Firmware 2.5.0 · Update wird eingespielt")
    end

    it "says the update was not installed after a rollback or failure" do
      %w[rolled_back failed].each do |state|
        expect(helper.mitmachbox_firmware_text(device("2.5.0", state: state, target: "2.6.0")))
          .to eq("Firmware 2.5.0 · Update nicht eingespielt, bisherige Version läuft weiter")
      end
    end

    it "shows no suffix without a target version" do
      expect(helper.mitmachbox_firmware_text(device("2.5.0", state: "idle"))).to eq("Firmware 2.5.0")
    end

    it "copes with a missing update block" do
      expect(helper.mitmachbox_firmware_text({ "firmware_version" => "2.5.0" })).to eq("Firmware 2.5.0")
    end
  end

  describe "#mitmachbox_period_text" do
    it "reads since and until for a started deployment with an end" do
      deployment = { "starts_at" => "2026-11-01T08:00:00Z", "ends_at" => "2026-11-30T22:59:00Z" }
      expect(helper.mitmachbox_period_text(deployment)).to eq("seit 01.11.2026 bis 30.11.2026")
    end

    it "reads since for an open-ended deployment" do
      expect(helper.mitmachbox_period_text({ "starts_at" => "2026-11-01T08:00:00Z", "ends_at" => nil })).to eq("seit 01.11.2026")
    end

    it "reads from for a deployment that has not started" do
      deployment = { "starts_at" => "2099-01-01T08:00:00Z", "ends_at" => "2099-02-01T08:00:00Z" }
      expect(helper.mitmachbox_period_text(deployment)).to eq("ab 01.01.2099 bis 01.02.2099")
      expect(helper.mitmachbox_period_text(deployment.merge("ends_at" => nil))).to eq("ab 01.01.2099")
    end

    it "shows the Berlin date" do
      expect(helper.mitmachbox_period_text({ "starts_at" => "2026-10-31T23:30:00Z", "ends_at" => nil })).to eq("seit 01.11.2026")
    end

    it "shows a dash for a start that is missing or unreadable, and drops an unreadable end" do
      expect(helper.mitmachbox_period_text({ "starts_at" => nil, "ends_at" => nil })).to eq("–")
      expect(helper.mitmachbox_period_text({ "starts_at" => "bald", "ends_at" => "2026-11-30T22:59:00Z" })).to eq("–")
      expect(helper.mitmachbox_period_text({ "starts_at" => "2026-11-01T08:00:00Z", "ends_at" => "später" }))
        .to eq("seit 01.11.2026")
    end
  end

  describe "#mitmachbox_time" do
    it "reads an ISO time and gives nil for a missing or unreadable one" do
      expect(helper.mitmachbox_time("2026-11-01T08:00:00Z")).to eq(Time.utc(2026, 11, 1, 8, 0))
      expect(helper.mitmachbox_time(nil)).to be_nil
      expect(helper.mitmachbox_time("")).to be_nil
      expect(helper.mitmachbox_time("gestern")).to be_nil
      expect(helper.mitmachbox_time(42)).to be_nil
    end
  end

  describe "#mitmachbox_interval_label" do
    it "names the three intervals" do
      expect(helper.mitmachbox_interval_label("live", 43_200)).to eq("Live – jede Minute")
      expect(helper.mitmachbox_interval_label("haeufig", 43_200)).to eq("Häufig – alle 15 Min.")
      expect(helper.mitmachbox_interval_label("normal", 43_200)).to eq("Normal – alle 12 Std.")
    end

    it "names the shorter normal of an older box" do
      expect(helper.mitmachbox_interval_label("normal", 7200)).to eq("Normal – alle 2 Std.")
    end

    it "leaves live and häufig as they are on an older box" do
      expect(helper.mitmachbox_interval_label("live", 7200)).to eq("Live – jede Minute")
    end

    it "has short forms for lists" do
      expect(helper.mitmachbox_interval_label("live", 7200, short: true)).to eq("live")
      expect(helper.mitmachbox_interval_label("haeufig", 7200, short: true)).to eq("häufig")
      expect(helper.mitmachbox_interval_label("normal", 7200, short: true)).to eq("normal")
    end
  end

  describe "#mitmachbox_window_badges" do
    def window(attrs = {})
      {
        "kind" => "weekly", "date" => nil, "weekdays" => [1, 2, 3, 4, 5],
        "starts_at_minute" => 540, "ends_at_minute" => 720, "interval" => "haeufig"
      }.merge(attrs.stringify_keys)
    end

    let(:active) { { "status" => "active" } }

    it "says running while an active deployment's window covers the Berlin time, and still names its volume" do
      expect(helper.mitmachbox_window_badges(window, active, now, normal_seconds: 43_200))
        .to eq(["läuft gerade", "≈ 1,6 MB/Monat"])
    end

    it "estimates the volume outside the window time" do
      outside = window("starts_at_minute" => 840, "ends_at_minute" => 960)
      # 8 syncs a day x 5 weekdays x 365.25 / 12 / 7 x 6 KB
      expect(helper.mitmachbox_window_badges(outside, active, now, normal_seconds: 43_200)).to eq(["≈ 1,0 MB/Monat"])
    end

    it "does not say running for a deployment that has not started" do
      scheduled = { "status" => "scheduled" }
      expect(helper.mitmachbox_window_badges(window, scheduled, now, normal_seconds: 43_200)).to eq(["≈ 1,6 MB/Monat"])
    end

    it "says over for a one-off window of a past day, without a volume" do
      once = window("kind" => "once", "date" => "2026-11-26", "weekdays" => [])
      expect(helper.mitmachbox_window_badges(once, active, now, normal_seconds: 43_200)).to eq(["vorbei"])
    end

    it "says running for a one-off window of today that covers the time" do
      once = window("kind" => "once", "date" => "2026-11-27", "weekdays" => [])
      expect(helper.mitmachbox_window_badges(once, active, now, normal_seconds: 43_200).first).to eq("läuft gerade")
    end

    it "copes with a weekly window without weekdays" do
      expect(helper.mitmachbox_window_badges(window("weekdays" => nil), active, now, normal_seconds: 43_200))
        .to eq(["≈ 0,0 MB/Monat"])
    end
  end

  describe "#mitmachbox_window_running?" do
    let(:window) do
      { "kind" => "weekly", "date" => nil, "weekdays" => [1, 2, 3, 4, 5], "starts_at_minute" => 540,
        "ends_at_minute" => 720 }
    end

    it "is true while an active deployment's window covers the Berlin wall clock" do
      expect(helper.mitmachbox_window_running?(window, { "status" => "active" }, now)).to be true
    end

    it "is false outside the window's minutes" do
      later = Time.utc(2026, 11, 27, 12, 0) # 13:00 in Berlin
      expect(helper.mitmachbox_window_running?(window, { "status" => "active" }, later)).to be false
    end

    it "is false on a weekday the window does not have" do
      saturday = Time.utc(2026, 11, 28, 10, 0)
      expect(helper.mitmachbox_window_running?(window, { "status" => "active" }, saturday)).to be false
    end

    it "is false for a deployment that is not active" do
      expect(helper.mitmachbox_window_running?(window, { "status" => "scheduled" }, now)).to be false
    end

    it "is false for a weekly window without weekdays" do
      expect(helper.mitmachbox_window_running?(window.merge("weekdays" => nil), { "status" => "active" }, now)).to be false
    end

    it "is true for a one-off window on its date and false on another" do
      once = window.merge("kind" => "once", "date" => "2026-11-27", "weekdays" => [])
      expect(helper.mitmachbox_window_running?(once, { "status" => "active" }, now)).to be true
      other_day = once.merge("date" => "2026-11-28")
      expect(helper.mitmachbox_window_running?(other_day, { "status" => "active" }, now)).to be false
    end
  end

  describe "#mitmachbox_minute_options" do
    it "labels the start grid from 0:00 to 23:45 and the end grid from 0:15 to 24:00" do
      starts = helper.mitmachbox_minute_options(Mitmachbox::WindowForm::START_MINUTES)
      ends = helper.mitmachbox_minute_options(Mitmachbox::WindowForm::END_MINUTES)

      expect(starts.first).to eq(["0:00", 0])
      expect(starts.last).to eq(["23:45", 1425])
      expect(starts.size).to eq 96
      expect(ends.first).to eq(["0:15", 15])
      expect(ends.last).to eq(["24:00", 1440])
      expect(helper.mitmachbox_minute_options([540, 555])).to eq([["9:00", 540], ["9:15", 555]])
    end
  end

  describe "#mitmachbox_location_suggestions" do
    def deployments_at(*locations)
      locations.map { |location| { "location" => location } }
    end

    it "lists the distinct locations, trimmed, without case duplicates (first spelling wins), sorted" do
      deployments = deployments_at("Rathaus", " bibliothek ", "rathaus", nil, "  ", "Bibliothek", "Aula")

      expect(helper.mitmachbox_location_suggestions(deployments)).to eq %w[Aula bibliothek Rathaus]
    end

    it "is empty without deployments or locations" do
      expect(helper.mitmachbox_location_suggestions([])).to eq []
      expect(helper.mitmachbox_location_suggestions(deployments_at(nil, ""))).to eq []
    end
  end

  describe "#mitmachbox_mb" do
    it "has one decimal with a German comma" do
      expect(helper.mitmachbox_mb(23.46)).to eq("23,5")
      expect(helper.mitmachbox_mb(4)).to eq("4,0")
      expect(helper.mitmachbox_mb(0.372)).to eq("0,4")
    end

    it "uses the decimal point in English" do
      I18n.with_locale(:en) { expect(helper.mitmachbox_mb(23.46)).to eq("23.5") }
    end
  end
end
