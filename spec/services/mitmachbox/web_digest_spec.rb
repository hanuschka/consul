require "rails_helper"

describe Mitmachbox::WebDigest do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  it "gives one connection and browser the same 32 hex digits all day" do
    morning = described_class.for("203.0.113.7", "Firefox", at: Time.zone.parse("2026-12-03 08:00"))
    evening = described_class.for("203.0.113.7", "Firefox", at: Time.zone.parse("2026-12-03 23:30"))

    expect(morning).to match(/\A\h{32}\z/)
    expect(evening).to eq(morning)
  end

  it "tells connections and browsers apart" do
    at = Time.zone.parse("2026-12-03 12:00")
    digest = described_class.for("203.0.113.7", "Firefox", at: at)

    expect(described_class.for("203.0.113.8", "Firefox", at: at)).not_to eq(digest)
    expect(described_class.for("203.0.113.7", "Safari", at: at)).not_to eq(digest)
  end

  it "starts over on the next day, with a new random salt" do
    today = described_class.for("203.0.113.7", "Firefox", at: Time.zone.parse("2026-12-03 23:59"))
    tomorrow = described_class.for("203.0.113.7", "Firefox", at: Time.zone.parse("2026-12-04 00:01"))

    expect(tomorrow).not_to eq(today)
  end

  it "keeps a day's salt for two days only, so an old digest leads back to nothing" do
    at = Time.zone.parse("2026-12-03 12:00")
    travel_to(at) { described_class.for("203.0.113.7", "Firefox") }

    travel_to(at + 1.day) do
      expect(cache.exist?("mitmachbox/web_digest_salt/2026-12-03")).to be true
    end
    travel_to(at + 2.days + 1.minute) do
      expect(cache.exist?("mitmachbox/web_digest_salt/2026-12-03")).to be false
    end
  end
end
