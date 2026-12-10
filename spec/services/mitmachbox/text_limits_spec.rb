require "rails_helper"

describe Mitmachbox::TextLimits do
  it "names the platform's caps" do
    expect(described_class::MAX).to eq("question" => 200, "option" => 40)
    expect(described_class::BOX).to eq("question" => 110, "option" => 20)
  end

  describe ".box_length" do
    it "is the box cap for a short German text" do
      expect(described_class.box_length("question", "Wie oft?")).to eq 110
      expect(described_class.box_length("option", "Ja")).to eq 20
    end

    it "is the length of a longer German text" do
      expect(described_class.box_length("option", "a" * 30)).to eq 30
    end

    it "never exceeds the cap of the kind" do
      expect(described_class.box_length("option", "a" * 90)).to eq 40
    end

    it "counts the normalised German: soft hyphens out, whitespace squeezed" do
      german = "a\u00ADb  " + ("c" * 27) + "\n"

      expect(described_class.box_length("option", german)).to eq 30
    end
  end
end
