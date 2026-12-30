require "rails_helper"

describe EvaluationStatements::Segmenter do
  def segments(text)
    result = described_class.call(text)
    result.each { expect(text[it.start_pos...it.end_pos]).to eq(it.text) }
    expect(result.map(&:number)).to eq((1..result.size).to_a)

    result.map(&:text)
  end

  it "cuts the example of the concept into two sentences" do
    text = "Der Spielplatz braucht mehr Schatten. Die Bänke sind kaputt, und nachts ist es zu dunkel."

    expect(segments(text)).to eq(
      ["Der Spielplatz braucht mehr Schatten.", "Die Bänke sind kaputt, und nachts ist es zu dunkel."]
    )
  end

  it "cuts after exclamation marks, question marks and ellipses" do
    expect(segments("Endlich! Wann geht es los? wer zahlt? Mal sehen … Danke."))
      .to eq(["Endlich!", "Wann geht es los?", "wer zahlt?", "Mal sehen …", "Danke."])
  end

  it "keeps the closing quotation mark with its sentence" do
    expect(segments("Er sagte: „Das reicht.“ Dann ging er."))
      .to eq(["Er sagte: „Das reicht.“", "Dann ging er."])
  end

  [
    "Wir brauchen Bänke, z. B. Holzbänke am See.",
    "Wir brauchen Bänke, z.B. Holzbänke am See.",
    "Das kostet ca. 300 Euro bzw. Material.",
    "In der Hauptstr. Richtung Bahnhof fehlt Licht.",
    "Am 12. Mai war es wieder laut.",
    "Bis zum 3. Bauabschnitt dauert es.",
    "Laut Dr. Muster und Nr. 7 geht das, d. h. Tempo 30.",
    "Es gibt Bänke, Tische usw. und Schatten."
  ].each do |sentence|
    it "does not cut inside: #{sentence}" do
      expect(segments(sentence)).to eq([sentence])
    end
  end

  it "cuts after a year and after usw. before a capital letter" do
    expect(segments("Das war 2024. Seitdem fehlt Licht usw. Bitte handeln."))
      .to eq(["Das war 2024.", "Seitdem fehlt Licht usw.", "Bitte handeln."])
  end

  it "cuts at line breaks and leaves out bullets" do
    expect(segments("Wünsche:\n- mehr Bänke\n• Schatten\n1. Licht"))
      .to eq(["Wünsche:", "mehr Bänke", "Schatten", "1. Licht"])
  end

  it "keeps positions right with umlauts and composed emojis" do
    text = "Schöne Grüße 👨‍👩‍👧‍👦! Größere Bäume 🌳 bitte. Tschüß"

    expect(segments(text)).to eq(["Schöne Grüße 👨‍👩‍👧‍👦!", "Größere Bäume 🌳 bitte.", "Tschüß"])
  end

  it "has no segment for a text without a word" do
    expect(segments("")).to eq([])
    expect(segments("👍 !!!\n---")).to eq([])
  end

  describe "long sentences" do
    it "cuts at a comma" do
      clause = "und dann kommt noch ein Halbsatz dazu"
      text = Array.new(20, clause).join(", ")
      parts = segments(text)

      expect(parts.map(&:length).max).to be <= 400
      expect(parts[..-2]).to all(end_with(","))
      expect(parts.join(" ")).to eq(text)
    end

    it "cuts at a space when there is no comma" do
      text = Array.new(200, "Wort").join(" ")
      parts = segments(text)

      expect(parts.map(&:length).max).to be <= 400
      expect(parts.join(" ")).to eq(text)
    end

    it "loses nothing without any space and splits no emoji" do
      text = "a👨‍👩‍👧‍👦" * 150
      parts = segments(text)

      expect(parts.size).to be > 1
      expect(parts.flat_map(&:grapheme_clusters)).to eq(text.grapheme_clusters)
      expect(segments("b" * 1000).join).to eq("b" * 1000)
    end
  end
end
