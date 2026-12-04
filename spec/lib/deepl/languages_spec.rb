require "rails_helper"

describe Deepl::Languages do
  it "keeps the instance-wide targets as they were, so every saved text goes to no extra language" do
    expect(described_class::TARGETS.keys).to match_array %w[de en fr es pt pt-br nl it pl ru zh-cn zh-tw]
    %w[tr uk ro bg cs].each do |locale|
      expect(described_class.supported?(locale)).to be false
      expect(described_class.target_for(locale)).to be_nil
    end
  end

  it "targets the languages a Mitmachbox box carries beyond the Consul ones, for the box only" do
    expect(described_class.mitmachbox_target_for("tr")).to eq "TR"
    expect(described_class.mitmachbox_target_for("uk")).to eq "UK"
    expect(described_class.mitmachbox_target_for("ro")).to eq "RO"
    expect(described_class.mitmachbox_target_for("bg")).to eq "BG"
    expect(described_class.mitmachbox_target_for("cs")).to eq "CS"
    expect(described_class.mitmachbox_target_for("en")).to eq "EN-GB"
    expect(described_class.mitmachbox_supported?("tr")).to be true
  end

  it "does not claim Croatian or Albanian, which DeepL does not list" do
    expect(described_class.supported?("hr")).to be false
    expect(described_class.supported?("sq")).to be false
    expect(described_class.mitmachbox_supported?("hr")).to be false
    expect(described_class.mitmachbox_supported?("sq")).to be false
  end

  it "keeps the sources as they were" do
    expect(described_class::SOURCES.keys).to match_array %w[de en fr es pt pt-br nl it pl ru zh-cn zh-tw]
  end
end
