require "rails_helper"

describe Mitmachbox::ResultsFilter do
  def filter(params)
    described_class.from_params(ActionController::Parameters.new(params))
  end

  describe ".from_params" do
    it "is blank and daily for no parameters" do
      result = filter({})

      expect(result.channel).to be_nil
      expect(result.language).to be_nil
      expect(result.basis).to be_nil
      expect(result.view).to eq("daily")
      expect(result.day).to be_nil
      expect(result).not_to be_active
    end

    it "reads channel, language, basis, view and day" do
      result = filter(channel: "web", language: "de", basis: "confirmed", view: "hourly", day: "2026-11-26")

      expect(result.channel).to eq("web")
      expect(result.language).to eq("de")
      expect(result.basis).to eq("confirmed")
      expect(result.view).to eq("hourly")
      expect(result.day).to eq(Date.new(2026, 11, 26))
    end

    it "accepts German, Leichte Sprache and the survey languages the platform knows" do
      codes = %w[de ls en tr uk cs]

      expect(codes.map { |code| filter(language: code).language }).to eq(codes)
    end

    it "drops a language the platform does not filter by, instead of asking it for a 400" do
      expect(%w[pt-BR fil ar da en-GB].map { |code| filter(language: code).language }).to all(be_nil)
    end

    it "accepts a plain hash with string keys" do
      expect(described_class.from_params("channel" => "web").channel).to eq("web")
    end

    it "drops values it does not accept" do
      result = filter(channel: "phone", language: "<script>", basis: "foo", view: "x", day: "31.02.")

      expect(result.channel).to be_nil
      expect(result.language).to be_nil
      expect(result.basis).to be_nil
      expect(result.view).to eq("daily")
      expect(result.day).to be_nil
    end

    it "drops a day that is not a calendar date" do
      expect(filter(day: "2026-02-31").day).to be_nil
      expect(filter(day: "20261126").day).to be_nil
    end

    it "drops parameters that are not strings" do
      result = filter(channel: ["web"], language: { a: "de" }, basis: ["all"])

      expect(result.channel).to be_nil
      expect(result.language).to be_nil
      expect(result.basis).to be_nil
    end

    it "keeps loc: as boxes without a place" do
      expect(filter(channel: "loc:").channel).to eq("loc:")
    end

    it "treats an empty channel as all" do
      expect(filter(channel: "").channel).to be_nil
    end
  end

  describe "#api_query" do
    it "is empty without a filter" do
      expect(filter({}).api_query).to eq({})
    end

    it "maps web to the source only" do
      expect(filter(channel: "web").api_query).to eq(source: "web")
    end

    it "maps loc: to boxes without a place" do
      expect(filter(channel: "loc:").api_query).to eq(source: "device", location: "")
    end

    it "maps loc:<place> to the place" do
      expect(filter(channel: "loc:Rathaus").api_query).to eq(source: "device", location: "Rathaus")
    end

    it "adds language and basis without nil values" do
      query = filter(channel: "web", language: "de", basis: "all", view: "hourly", day: "2026-11-26").api_query

      expect(query).to eq(source: "web", language: "de", basis: "all")
    end
  end

  describe "#open_answers_query" do
    it "has no basis" do
      query = filter(channel: "loc:Rathaus", language: "de", basis: "confirmed").open_answers_query

      expect(query).to eq(source: "device", location: "Rathaus", language: "de")
    end

    it "is empty without a channel or language" do
      expect(filter(basis: "all").open_answers_query).to eq({})
    end
  end

  describe "#active?" do
    it "is true for a channel, a language or a basis" do
      expect(filter(channel: "web")).to be_active
      expect(filter(language: "de")).to be_active
      expect(filter(basis: "all")).to be_active
    end

    it "ignores view and day" do
      expect(filter(view: "hourly", day: "2026-11-26")).not_to be_active
    end
  end

  describe "#to_h" do
    it "holds the non-blank URL parameters" do
      result = filter(channel: "loc:", language: "de", basis: "x", view: "hourly", day: "2026-11-26")

      expect(result.to_h).to eq(channel: "loc:", language: "de", view: "hourly", day: "2026-11-26")
    end

    it "leaves out the default view" do
      expect(filter(channel: "web").to_h).to eq(channel: "web")
    end

    it "is empty for a blank filter" do
      expect(filter({}).to_h).to eq({})
    end
  end

  describe "#merge" do
    it "returns a new filter with the overrides" do
      original = filter(channel: "web", language: "de")
      merged = original.merge(language: "en", view: "hourly", day: Date.new(2026, 11, 26))

      expect(merged.channel).to eq("web")
      expect(merged.language).to eq("en")
      expect(merged.view).to eq("hourly")
      expect(merged.day).to eq(Date.new(2026, 11, 26))
      expect(original.language).to eq("de")
      expect(original.view).to eq("daily")
    end

    it "clears a value with nil or an empty string" do
      merged = filter(channel: "web", language: "de").merge(channel: "", language: nil)

      expect(merged.channel).to be_nil
      expect(merged.language).to be_nil
    end

    it "drops invalid overrides like invalid parameters" do
      expect(filter({}).merge(basis: "foo").basis).to be_nil
      expect(filter({}).merge(view: "x").view).to eq("daily")
    end
  end

  describe ".channel_value" do
    it "is web for the online channel" do
      expect(described_class.channel_value("source" => "web", "location" => nil)).to eq("web")
    end

    it "is loc:<place> for boxes at a place" do
      expect(described_class.channel_value("source" => "device", "location" => "Rathaus")).to eq("loc:Rathaus")
    end

    it "is loc: for boxes without a place" do
      expect(described_class.channel_value("source" => "device", "location" => nil)).to eq("loc:")
    end

    it "round-trips through the filter" do
      value = described_class.channel_value("source" => "device", "location" => "Rathaus")

      expect(filter(channel: value).api_query).to eq(source: "device", location: "Rathaus")
    end
  end
end
