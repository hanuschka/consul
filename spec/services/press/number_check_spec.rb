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
    expect(unbacked("80\u00A0% und 81\u202F%")).to eq(["81\u202F%"])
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

  # The facts write a period in words, as the graphics do; an admin may still
  # type its dates as digits in an edited text.
  describe "a period written in words" do
    it "backs its dates written as digits, with or without leading zeros" do
      facts = { "zeitraum" => "12. Oktober bis 2. November 2026" }

      expect(unbacked("vom 12.10.2026 bis 02.11.2026", facts)).to eq([])
      expect(unbacked("vom 12.10.2026 bis 2.11.2026", facts)).to eq([])
      expect(unbacked("vom 13.10.2026 bis 2.11.2026", facts)).to eq(%w[13 10])
    end

    it "takes month and year of the end for a start that leaves them out" do
      facts = { "zeitraum" => "12. bis 30. November 2026" }

      expect(unbacked("vom 12.11.2026 bis 30.11.2026", facts)).to eq([])
      expect(unbacked("am 14.11.2026", facts)).to eq(%w[14 11])
    end

    it "backs one date and the open start or end of a period" do
      expect(unbacked("am 2.11.2026", { "zeitraum" => "2. November 2026" })).to eq([])
      expect(unbacked("seit 1.11.2026", { "zeitraum" => "ab 1. November 2026" })).to eq([])
    end

    it "does not take a numbered list item for a date" do
      expect(unbacked("am 12.11.2026", { "text" => "Schritt 12. November ist kein Datum ohne Jahr" }))
        .not_to eq([])
    end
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

  describe "German thousands separators next to punctuation" do
    it "reads 1.240 as one number before a comma, a full stop, a bracket and a dash" do
      expect(unbacked("Insgesamt 1.240, davon 412 Vorschläge.", { "a" => 1240, "b" => 412 })).to eq([])
      expect(unbacked("Es waren 1.240. Danach ging es weiter.")).to eq([])
      expect(unbacked("Zahlen (1.240) und 1.240-mal")).to eq([])
      expect(unbacked("1.240; 98 und 122")).to eq([])
    end

    it "flags the whole number, not a part of it" do
      expect(unbacked("Insgesamt 1.241, davon 412.", {})).to eq(%w[1.241 412])
      expect(unbacked("Es waren 2.400, davon 98")).to eq(%w[2.400])
    end

    it "keeps a decimal part after the thousands separator together" do
      expect(unbacked("Zusammen 1.240,5 Stunden", { "stunden" => 1240.5 })).to eq([])
      expect(unbacked("Zusammen 1.240,5 Stunden", { "stunden" => 1240 })).to eq(["1.240,5"])
    end

    it "reads a no-break or narrow no-break space as a thousands separator" do
      expect(unbacked("1\u00A0240 Menschen und 80 %")).to eq([])
      expect(unbacked("1\u202F240 Menschen")).to eq([])
      expect(unbacked("1\u00A0241 Menschen")).to eq(["1\u00A0241"])
    end

    it "does not take a plain space for a thousands separator" do
      expect(unbacked("1 240 Menschen")).to eq(%w[240])
    end

    it "reads digits around a comma without a space as one decimal number" do
      expect(unbacked("98,122 ist keine Aufzählung", {})).to eq(["98,122"])
    end
  end

  it "does not read the digits of a link without a scheme as numbers" do
    facts = { "teilnehmende_gesamt" => 640 }

    expect(unbacked("Mehr unter beteiligung.beispiel.de/p/ab77 oder demokratie.today/x9", facts)).to eq([])
    expect(unbacked("Mehr unter stadt.de/p/ab77 für 640 Menschen und 77 Gäste", facts)).to eq(["77"])
  end

  it "flags nothing in a realistic press release whose numbers all come from the facts" do
    facts = {
      "organisation" => "Stadt Beispiel", "projekt" => "Neue Bibliothek",
      "projektseite" => "https://beteiligung.example/neue-bibliothek",
      "so_geht_es_weiter" => "Die Ergebnisse gehen im Frühjahr 2027 in den Stadtrat.",
      "teilnehmende_gesamt" => 1240,
      "kennzahlen" => [{ "wert" => "412", "beschriftung" => "Vorschläge" },
                       { "wert" => "1.240", "beschriftung" => "Teilnahmen" }],
      "phasen" => [
        { "phase" => "Ideen sammeln", "art" => "Vorschläge", "zeitraum" => %w[12.10.2026 02.11.2026],
          "kennzahlen" => [{ "wert" => "412", "beschriftung" => "Vorschläge" },
                           { "wert" => "3.480", "beschriftung" => "Stimmen" }] },
        { "phase" => "Abstimmung", "art" => "Abstimmung", "zeitraum" => %w[03.11.2026 23.11.2026],
          "kennzahlen" => [{ "wert" => "98", "beschriftung" => "Ja-Stimmen" },
                           { "wert" => "122", "beschriftung" => "abgegebene Stimmen" }] }
      ]
    }
    text = <<~TEXT
      Neue Bibliothek: Stadt Beispiel zieht Bilanz
      Insgesamt 1.240, davon 412 Vorschläge: Stadt Beispiel beteiligt zur Bibliothek

      Die Stadt Beispiel hat die Bürgerinnen und Bürger zur Neuen Bibliothek beteiligt. In der ersten Phase, "Ideen sammeln", konnten sie vom 12.10.2026 bis zum 02.11.2026 Vorschläge einreichen. Es kamen 412 Vorschläge zusammen, die mit 3.480 Stimmen bewertet wurden.

      In der zweiten Phase, "Abstimmung" (03.11.2026 bis 23.11.2026), gaben 98 von 122 Stimmen ein Ja ab, das sind 80 Prozent. Die Beteiligung ist nicht repräsentativ.

      [Zitat Bürgermeister/in]

      Die Ergebnisse gehen im Frühjahr 2027 in den Stadtrat. Mehr Informationen unter https://beteiligung.example/neue-bibliothek.
    TEXT

    expect(unbacked(text, facts)).to eq([])
    expect(unbacked(text.sub("3.480", "3.481"), facts)).to eq(["3.481"])
  end

  it "ignores booleans and nil in the facts" do
    expect(unbacked("2 Gruppen", { "klein" => true, "beschreibung" => nil })).to eq(["2"])
  end
end
