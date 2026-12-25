require "rails_helper"

describe ProjektTemplate::Amount do
  it "reads a sum the way people type it" do
    ["50000", "50.000", "50 000", "50.000 €", "50.000 Euro", " 50000€ "].each do |value|
      expect(ProjektTemplate::Amount.parse(value)).to eq 50_000
      expect(ProjektTemplate::Amount.normalize(value)).to eq "50.000"
    end

    expect(ProjektTemplate::Amount.normalize("1250000")).to eq "1.250.000"
    expect(ProjektTemplate::Amount.normalize("900")).to eq "900"
  end

  it "does not guess what is not a whole sum above zero" do
    ["", nil, "0", "50.00", "50.000,50", "rund 50.000", "-500", "50.000 bis 60.000"].each do |value|
      expect(ProjektTemplate::Amount.parse(value)).to be_nil
      expect(ProjektTemplate::Amount.normalize(value)).to eq value
    end
  end
end
