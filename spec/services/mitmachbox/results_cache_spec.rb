require "rails_helper"
require "mitmachbox/error"

describe Mitmachbox::ResultsCache do
  let(:store) { ActiveSupport::Cache::MemoryStore.new }

  before { allow(Rails).to receive(:cache).and_return(store) }

  it "caches for 50 seconds" do
    expect(described_class::TTL).to eq(50.seconds)
  end

  it "does not call the block again for the same arguments" do
    values = [1, 2]

    first = described_class.fetch(7, :summary, { source: "web" }) { values.shift }
    second = described_class.fetch(7, :summary, { source: "web" }) { values.shift }

    expect(first).to eq(1)
    expect(second).to eq(1)
    expect(values).to eq([2])
  end

  it "calls the block again for another query, kind or survey" do
    values = [1, 2, 3, 4]

    results = [
      described_class.fetch(7, :summary, { source: "web" }) { values.shift },
      described_class.fetch(7, :summary, { source: "device" }) { values.shift },
      described_class.fetch(7, :timeline, { source: "web" }) { values.shift },
      described_class.fetch(8, :summary, { source: "web" }) { values.shift }
    ]

    expect(results).to eq([1, 2, 3, 4])
  end

  it "treats a query with the same pairs in another order as the same" do
    values = [1, 2]

    described_class.fetch(7, :summary, { source: "web", language: "de" }) { values.shift }
    again = described_class.fetch(7, :summary, { language: "de", source: "web" }) { values.shift }

    expect(again).to eq(1)
  end

  it "keeps an empty string apart from a missing value" do
    values = [1, 2]

    described_class.fetch(7, :summary, { location: "" }) { values.shift }
    other = described_class.fetch(7, :summary, {}) { values.shift }

    expect(other).to eq(2)
  end

  it "calls the block again after expire, for the figures of that survey only" do
    values = [1, 2, 3, 4, 5]

    described_class.fetch(7, :summary) { values.shift }
    described_class.fetch(7, :timeline, { day: "2026-11-27" }) { values.shift }
    described_class.fetch(8, :summary) { values.shift }

    described_class.expire(7)

    expect(described_class.fetch(7, :summary) { values.shift }).to eq(4)
    expect(described_class.fetch(7, :timeline, { day: "2026-11-27" }) { values.shift }).to eq(5)
    expect(described_class.fetch(8, :summary) { raise "must be cached" }).to eq(3)
  end

  it "can expire a survey that was never cached" do
    expect { described_class.expire(7) }.not_to raise_error
    expect(described_class.fetch(7, :summary) { :fresh }).to eq(:fresh)
  end

  it "caches nothing when the block raises" do
    calls = 0

    expect do
      described_class.fetch(7, :summary) do
        calls += 1
        raise Mitmachbox::ConnectionError, "down"
      end
    end.to raise_error(Mitmachbox::ConnectionError)

    value = described_class.fetch(7, :summary) do
      calls += 1
      :ok
    end

    expect(value).to eq(:ok)
    expect(calls).to eq(2)
  end

  it "expires entries after 50 seconds" do
    values = [1, 2]

    described_class.fetch(7, :summary) { values.shift }

    travel(49.seconds) do
      expect(described_class.fetch(7, :summary) { values.shift }).to eq(1)
    end

    travel(51.seconds) do
      expect(described_class.fetch(7, :summary) { values.shift }).to eq(2)
    end
  end

  it "keeps the generation alive for longer than one entry" do
    values = [1, 2, 3]

    described_class.fetch(7, :summary) { values.shift }

    travel(30.seconds) do
      described_class.fetch(7, :timeline) { values.shift }
    end

    # The summary is gone by now, the timeline (written at 30 s) is not: its
    # generation must have outlived the first entry.
    travel(60.seconds) do
      expect(described_class.fetch(7, :timeline) { values.shift }).to eq(2)
    end
  end
end
