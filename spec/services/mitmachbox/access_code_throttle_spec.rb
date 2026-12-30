require "rails_helper"

describe Mitmachbox::AccessCodeThrottle do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def throttle(ip, session = {})
    Mitmachbox::AccessCodeThrottle.new(session: session, ip: ip)
  end

  it "blocks a session after ten failures" do
    session = {}
    10.times { throttle("192.0.2.1", session).record_failure! }

    expect(throttle("192.0.2.1", session)).to be_blocked
    expect(throttle("192.0.2.1", {})).not_to be_blocked
  end

  it "blocks an IP after fifty failures, whatever the session" do
    50.times { throttle("192.0.2.1", {}).record_failure! }

    expect(throttle("192.0.2.1", {})).to be_blocked
    expect(throttle("192.0.2.2", {})).not_to be_blocked
  end

  it "forgets a session's failures after ten minutes" do
    session = {}
    10.times { throttle("192.0.2.1", session).record_failure! }

    travel_to(11.minutes.from_now) do
      expect(throttle("192.0.2.1", session)).not_to be_blocked
    end
  end

  it "keeps an IP blocked for an hour, then forgets it" do
    50.times { throttle("192.0.2.1", {}).record_failure! }

    travel_to(59.minutes.from_now) do
      expect(throttle("192.0.2.1", {})).to be_blocked
    end
    travel_to(61.minutes.from_now) do
      expect(throttle("192.0.2.1", {})).not_to be_blocked
    end
  end

  it "counts IPv6 addresses per /64" do
    50.times { |n| throttle("2001:db8:1:2::#{n.to_s(16)}", {}).record_failure! }

    expect(throttle("2001:db8:1:2:abcd:ef01:2345:6789", {})).to be_blocked
    expect(throttle("2001:db8:1:3::1", {})).not_to be_blocked
  end

  it "copes with an address it cannot parse" do
    expect { throttle("not-an-ip", {}).record_failure! }.not_to raise_error
  end
end
