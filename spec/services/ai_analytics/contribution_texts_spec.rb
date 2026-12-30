require "rails_helper"

describe AiAnalytics::ContributionTexts do
  it "removes markup and keeps paragraphs apart" do
    raw = "<h2>Mehr Grün</h2><p>Bänke &amp; Bäume</p><ul><li>Linde</li><li>Ahorn</li></ul>" \
          "<script>alert(1)</script>"
    text = described_class.new([raw])[raw]

    expect(text).to start_with("Mehr Grün Bänke & Bäume")
    expect(text).to match(/Linde\W+Ahorn/)
    expect(text).not_to include("alert")
  end

  it "keeps plain text with comparison signs" do
    raw = "Tempo < 30 ist gut, Lärm > 60 dB nicht. Ich <3 Bäume"

    expect(described_class.new([raw])[raw]).to eq(raw)
  end

  it "leaves every text whole while all of them fit together" do
    long = "a" * 900
    texts = described_class.new([long, "b" * 100], max_total: 1000)

    expect(texts[long]).to eq(long)
    expect(texts.limit).to be_nil
    expect(texts.shortened_count).to eq(0)
  end

  it "measures the text without its markup" do
    raw = "<p class=\"#{"x" * 500}\">kurz</p>"

    expect(described_class.new([raw], max_total: 10).limit).to be_nil
  end

  it "shortens only the longest texts when they do not fit" do
    short = "a" * 100
    long = "b" * 2000
    longer = "c" * 5000
    texts = described_class.new([longer, short, long], max_total: 1100)

    expect(texts[short]).to eq(short)
    expect(texts[long].length).to eq(500)
    expect(texts[longer].length).to eq(500)
    expect(texts.limit).to eq(500)
    expect(texts.shortened_count).to eq(2)
  end

  it "counts a text as often as it was contributed" do
    same = "a" * 600

    expect(described_class.new([same, same], max_total: 1000).shortened_count).to eq(2)
  end

  it "reads a missing text as empty" do
    expect(described_class.new([nil, "a"])[nil]).to eq("")
  end
end
