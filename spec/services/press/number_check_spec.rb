require "rails_helper"

describe Press::NumberCheck do
  def unbacked(text, facts = { "teilnehmende_gesamt" => 1240, "ja" => 98, "beantwortet" => 122 })
    described_class.new(facts).unbacked(text)
  end

  it "accepts numbers from the facts and percentages derived from two of them" do
    expect(unbacked("1.240 Menschen, 80 % (98 von 122)")).to eq([])
  end

  it "flags 73 % when 73 is not in the facts" do
    expect(unbacked("73 %")).to eq(["73 %"])
    expect(unbacked("Das sind 73 Prozent.")).to eq(["73 Prozent"])
  end

  it "backs 1.240 by the fact 1240" do
    expect(unbacked("1.240 Menschen")).to eq([])
    expect(unbacked("1.241 Menschen")).to eq(["1.241"])
  end

  it "reads a percentage after a no-break or narrow no-break space" do
    expect(unbacked("80 % und 81 %")).to eq(["81 %"])
  end

  it "flags an integer above 1 that is not in the facts" do
    expect(unbacked("123 Menschen und 98 Ja-Stimmen")).to eq(["123"])
  end

  it "takes numbers nested anywhere in the facts, in strings and as values" do
    facts = { "phasen" => [{ "phase" => "Linie 7", "kennzahlen" => [{ "wert" => "57", "beschriftung" => "Vorschläge" }] }] }

    expect(unbacked("Linie 7 mit 57 Vorschlägen", facts)).to eq([])
    expect(unbacked("58 Vorschläge", facts)).to eq(["58"])
  end

  it "backs a whole percentage that two integer facts give" do
    facts = { "a" => 98, "b" => 1240 }

    expect(unbacked("8 %", facts)).to eq([])
    expect(unbacked("9 %", facts)).to eq(["9 %"])
  end

  it "always accepts 0 and 1 and the percentages 0 and 100" do
    expect(unbacked("1 Person, 0 Stimmen", {})).to eq([])
    expect(unbacked("0 % und 100 %", {})).to eq([])
    expect(unbacked("1 %", {})).to eq(["1 %"])
  end

  it "backs the dates of the period and does not read their parts as numbers" do
    facts = { "phasen" => [{ "zeitraum" => ["12.10.2026", "02.11.2026"] }] }

    expect(unbacked("vom 12.10.2026 bis 02.11.2026", facts)).to eq([])
    expect(unbacked("vom 13.10.2026 bis 02.11.2026", facts)).to eq(["13"])
  end

  it "compares decimals at one decimal place" do
    expect(unbacked("im Schnitt 3,5", { "schnitt" => 3.46 })).to eq([])
    expect(unbacked("im Schnitt 3,5", { "schnitt" => 3.4 })).to eq(["3,5"])
  end

  it "lists each unbacked number once, in order" do
    expect(unbacked("81 %, 81 % und 77", {})).to eq(["81 %", "77"])
  end

  it "never lets the digits of a link back a number, nor reads them as one" do
    facts = { "projektseite" => "https://beispiel.de/p/ab77cd23", "teilnehmende_gesamt" => 640 }

    expect(unbacked("Kurz, aber 77 Menschen.", facts)).to eq(["77"])
    expect(unbacked("640 machten mit: https://beispiel.de/p/ab77cd23", facts)).to eq([])
  end

  it "ignores booleans and nil in the facts" do
    expect(unbacked("2 Gruppen", { "klein" => true, "beschreibung" => nil })).to eq(["2"])
  end
end
