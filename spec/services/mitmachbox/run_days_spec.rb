require "rails_helper"

describe Mitmachbox::RunDays do
  def run(hourly)
    described_class.call("hourly" => hourly)
  end

  it "counts the answers per day from the first to the last day with answers" do
    result = run([{ "hour" => "2026-11-10T09:00", "count" => 3 }, { "hour" => "2026-11-10T17:00", "count" => 2 },
                  { "hour" => "2026-11-11T08:00", "count" => 1 }])

    expect(result[:dates]).to eq [Date.new(2026, 11, 10), Date.new(2026, 11, 11)]
    expect(result[:counts]).to eq [5, 1]
  end

  it "fills the days without answers in between with zero" do
    result = run([{ "hour" => "2026-11-27T10:00", "count" => 4 }, { "hour" => "2026-11-24T10:00", "count" => 1 }])

    expect(result[:dates]).to eq (Date.new(2026, 11, 24)..Date.new(2026, 11, 27)).to_a
    expect(result[:counts]).to eq [1, 0, 0, 4]
  end

  it "reaches beyond 14 days and over a month change" do
    result = run([{ "hour" => "2026-10-30T10:00", "count" => 1 }, { "hour" => "2026-11-27T10:00", "count" => 1 }])

    expect(result[:dates].size).to eq 29
    expect(result[:counts].first).to eq 1
    expect(result[:counts].last).to eq 1
    expect(result[:counts].sum).to eq 2
  end

  it "handles a single day" do
    result = run([{ "hour" => "2026-11-20T23:00", "count" => 7 }])

    expect(result).to eq(dates: [Date.new(2026, 11, 20)], counts: [7])
  end

  it "skips malformed entries" do
    result = run([nil, "2026-11-20T10:00", 5, { "count" => 2 }, { "hour" => nil, "count" => 2 },
                  { "hour" => "kaputt", "count" => 2 }, { "hour" => "2026-13-45T10:00", "count" => 2 },
                  { "hour" => "2026-11-20T10:00", "count" => "x" }, { "hour" => "2026-11-21T10:00", "count" => 0 },
                  { "hour" => "2026-11-22T10:00", "count" => 3 }])

    expect(result).to eq(dates: [Date.new(2026, 11, 22)], counts: [3])
  end

  it "is empty without hourly data" do
    empty = { dates: [], counts: [] }

    expect(run([])).to eq empty
    expect(run(nil)).to eq empty
    expect(described_class.call({})).to eq empty
    expect(described_class.call(nil)).to eq empty
    expect(run("not a list")).to eq empty
  end
end
