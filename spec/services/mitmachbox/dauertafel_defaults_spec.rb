require "rails_helper"

describe Mitmachbox::DauertafelDefaults do
  let(:options) do
    {
      "style_directions" => [{ "key" => "klar", "label" => "Klar" }, { "key" => "karte", "label" => "Karte" }],
      "limits" => { "kopfzeile" => 40, "claim" => 60, "strip_logos" => 4 }
    }
  end

  before do
    set_setting("org_name", "Stadt Beispiel")
    set_setting("brand_color", "#336699")
  end

  it "prefills the first template, the instance colour and the organisation as Kopfzeile" do
    expect(described_class.new(options: options).call).to eq(
      "design" => { "template" => "klar" },
      "brand_colors" => { "primary" => "#336699" },
      "content" => { "kopfzeile" => "Stadt Beispiel" }
    )
  end

  it "writes a short or upper-case hex colour as #rrggbb" do
    set_setting("brand_color", " #A1B ")

    expect(described_class.new(options: options).call["brand_colors"]).to eq("primary" => "#aa11bb")
  end

  it "leaves the colour out when the instance has no usable one" do
    ["", "blue", "#12345", nil].each do |value|
      set_setting("brand_color", value)

      expect(described_class.new(options: options).call).not_to have_key("brand_colors")
    end
  end

  it "cuts the Kopfzeile after a whole word to the limit of the options" do
    set_setting("org_name", "Große Kreisstadt Beispielhausen an der Donau")

    expect(described_class.new(options: options).call["content"])
      .to eq("kopfzeile" => "Große Kreisstadt Beispielhausen an der")
  end

  it "leaves the Kopfzeile out without an organisation name" do
    set_setting("org_name", "  ")

    expect(described_class.new(options: options).call).not_to have_key("content")
  end

  it "tolerates missing or malformed options: no template, the platform's Kopfzeile limit" do
    set_setting("org_name", "A" * 50)

    malformed = [nil, {}, "x", { "style_directions" => "x", "limits" => [1] },
                 { "style_directions" => [{ "key" => { "a" => 1 } }] }]

    malformed.each do |value|
      result = described_class.new(options: value).call

      expect(result).not_to have_key("design")
      expect(result["content"]).to eq("kopfzeile" => "A" * 40)
    end
  end

  it "runs without options" do
    expect(described_class.new.call).to eq(
      "brand_colors" => { "primary" => "#336699" }, "content" => { "kopfzeile" => "Stadt Beispiel" }
    )
  end
end
