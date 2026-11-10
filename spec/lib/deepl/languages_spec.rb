require "rails_helper"

describe Deepl::Languages do
  it "targets the languages a Mitmachbox box carries beyond the Consul ones" do
    expect(described_class.target_for("tr")).to eq "TR"
    expect(described_class.target_for("uk")).to eq "UK"
    expect(described_class.target_for("ro")).to eq "RO"
    expect(described_class.target_for("bg")).to eq "BG"
    expect(described_class.target_for("cs")).to eq "CS"
  end

  it "does not claim Croatian or Albanian, which DeepL does not list" do
    expect(described_class.supported?("hr")).to be false
    expect(described_class.supported?("sq")).to be false
  end

  it "keeps the sources as they were" do
    expect(described_class::SOURCES.keys).to match_array %w[de en fr es pt pt-br nl it pl ru zh-cn zh-tw]
  end
end
