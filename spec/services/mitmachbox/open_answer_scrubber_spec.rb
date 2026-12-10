require "rails_helper"

RSpec.describe Mitmachbox::OpenAnswerScrubber do
  def scrub(text)
    described_class.scrub(text)
  end

  def scrubbed(text)
    scrub(text).text
  end

  it "uses the binding placeholder" do
    expect(described_class::PLACEHOLDER).to eq("[entfernt]")
  end

  shared_examples "removed" do |inputs|
    inputs.each do |input|
      it "removes #{input.inspect}" do
        result = scrub(input)
        expect(result.text).to eq("[entfernt]")
        expect(result).to be_changed
      end
    end
  end

  # What a citizen might write around the personal data: the data goes, the
  # rest stays.
  shared_examples "removed inside a sentence" do |pairs|
    pairs.each do |input, expected|
      it "turns #{input.inspect} into #{expected.inspect}" do
        result = scrub(input)
        expect(result.text).to eq(expected)
        expect(result).to be_changed
      end
    end
  end

  describe "mail addresses" do
    include_examples "removed", [
      "max.muster@web.de",
      "Max.Muster@Web.DE",
      "m_u+x@sub.domain-name.co.uk",
      "bürger@stadt.de",
      "name (at) domain.de",
      "name [at] domain.de",
      "name{at}domain.de",
      "name(ät)web.de",
      "name (at) domain punkt de",
      "name [at] domain punkt de",
      "name [at] domain [punkt] de",
      "name (at) domain (dot) de",
      "max punkt muster (at) web punkt de",
      "name AT web.de",
      "name @ web.de"
    ]

    include_examples "removed inside a sentence", {
      "Schreibt mir an max.muster@web.de, danke." => "Schreibt mir an [entfernt], danke.",
      "Mail an max [at] web punkt de bitte" => "Mail an [entfernt] bitte",
      "Erreichbar unter max.muster (at) web.de." => "Erreichbar unter [entfernt]."
    }
  end

  describe "URLs and handles" do
    include_examples "removed", [
      "https://x.de/a",
      "http://www.stadt.de/a/b?c=1#d",
      "HTTPS://STADT.DE/A",
      "www.stadt.de",
      "stadt-augsburg.de",
      "stadt-augsburg.de/beteiligung/seite",
      "mein.blog.example.com",
      "stadt.de:8080/x",
      "facebook.com/max.muster",
      "@max_muster",
      "@max.muster"
    ]

    it "keeps the sentence around a URL" do
      expect(scrubbed("Siehe www.stadt.de oder https://x.de/a.")).to eq("Siehe [entfernt] oder [entfernt]")
    end

    it "does not read a missing space after a full stop as an address" do
      expect(scrub("Es ist gut.Es geht so.")).not_to be_changed
      expect(scrub("Bitte schnell.In der Stadt fehlt viel.")).not_to be_changed
    end

    it "keeps an @ that stands for 'at' with a time" do
      expect(scrub("Treffen @ 18 Uhr")).not_to be_changed
    end
  end

  describe "phone numbers" do
    include_examples "removed", [
      "0821 123456",
      "+49 821 1234-56",
      "0170/1234567",
      "0170 1234567",
      "01701234567",
      "0821/123456",
      "0821-123456",
      "0821 / 123 45 6",
      "0821 12 34 56",
      "(0821) 123456",
      "(0821) 12 34 56",
      "+49 (0) 821 123456",
      "+49(0)821123456",
      "+49-170-1234567",
      "+49 170 1234567",
      "0049 821 123456",
      "0049170 1234567",
      "0151 23456789",
      "0160 9876543",
      "+43 1 5851234",
      "0821 123456-0",
      "08 21 12 34 56",
      "0 8 2 1 1 2 3 4 5 6",
      "0821 123 456",
      "0821 123 4567"
    ]

    include_examples "removed inside a sentence", {
      "Ruf mich an: 0821 123456." => "Ruf mich an: [entfernt].",
      "Tel. 0170/1234567 oder per Mail" => "Tel. [entfernt] oder per Mail",
      "Handy +49 170 1234567, danke" => "Handy [entfernt], danke"
    }

    it "reads a no-break or narrow no-break space inside the number" do
      expect(scrubbed("0821 123456")).to eq("[entfernt]")
      expect(scrubbed("+49 821 123456")).to eq("[entfernt]")
    end
  end

  describe "street and house number" do
    include_examples "removed", [
      "Hauptstraße 12",
      "Hauptstrasse 12",
      "Hauptstr. 12",
      "Hauptstr 12",
      "Hauptstr.12",
      "Hauptstraße 12a",
      "Hauptstraße 12 A",
      "Hauptstraße Nr. 12",
      "Bahnhofstraße 12-14",
      "Bahnhofstraße 12 - 14",
      "Bahnhofstraße 12/14",
      "Karl-Marx-Allee 5",
      "Am Markt 3a",
      "am Markt 3",
      "An der alten Mühle 5",
      "Zum Löwen 2",
      "Auf dem Berg 7",
      "In der Au 4",
      "Kirchweg 5",
      "Lindenallee 17",
      "Schillerplatz 1",
      "Rathausgasse 9",
      "Stadtring 20",
      "Rheinufer 11",
      "Berliner Straße 12",
      "Goethe Str. 3",
      "Lindenstraße 5b",
      "Kirchweg 7, 86150",
      "Hauptstraße 12, 86150 Augsburg",
      "Kirchweg 7 86150",
      "Hausnummer 12 in der Bahnhofstr.",
      "Hausnummer 12 in der Bahnhofstraße",
      "Hausnr. 3 an der Berliner Straße",
      "Bahnhofstr. Hausnummer 12",
      "Mühlenpfad 3",
      "Schlossdamm 8",
      "Waldsteig 6",
      "Hauptchaussee 4"
    ]

    include_examples "removed inside a sentence", {
      "Ich wohne in der Hauptstraße 12 und sehe es täglich." => "Ich wohne in der [entfernt] und sehe es täglich.",
      "Wir wohnen Am Markt 3a." => "Wir wohnen [entfernt].",
      "Am Rathausplatz 4." => "[entfernt]."
    }

    include_examples "removed inside a sentence", {
      "Ich wohne Am Markt 3." => "Ich wohne [entfernt].",
      "Ich wohne am Markt 3, direkt neben der Post." => "Ich wohne [entfernt], direkt neben der Post.",
      "Am Markt 3 wohne ich seit Jahren" => "[entfernt] wohne ich seit Jahren",
      "Hauptstraße 12 Augsburg" => "[entfernt] Augsburg",
      "Wir wohnen Hauptstr. 12 und Am Markt 3." => "Wir wohnen [entfernt] und [entfernt].",
      "Wir wohnen am Bahnhof 2." => "Wir wohnen [entfernt].",
      "Ich bin die Nachbarin, Hausnummer 12 in der Bahnhofstr. Danke." => "Ich bin die Nachbarin, [entfernt] Danke."
    }

    # An ordinary noun with a count or a measure is not an address (these
    # would gut word counts and themes in city surveys).
    [
      "Parkplatz 2 ist zu klein",
      "Radweg 3 Meter breit",
      "Fußweg 5 Minuten lang",
      "Auf dem Spielplatz 2 Rutschen",
      "In der Stadt 3 Busse",
      "Am Bahnhof 2 Aufzüge",
      "Bei der Post 5 Minuten warten",
      "Am Markt 3 Bänke mehr",
      "Schulweg 4 km lang",
      "Der Spielplatz 3 Kinder",
      "Kinderspielplatz 2 Euro Eintritt",
      "Fahrradweg 2 Meter breit",
      "Sportplatz 1 Mal pro Woche",
      "Am Bahnhof 2 mal pro Stunde",
      "Alter Ring 7 Bäume gefällt",
      "Stellplatz 2 Autos"
    ].each do |text|
      it "keeps #{text.inspect}" do
        expect(scrub(text)).not_to be_changed
      end
    end

    it "keeps a street without a house number" do
      expect(scrub("In der Hauptstraße fehlt eine Ampel.")).not_to be_changed
    end

    it "keeps a time or a measure after am/im" do
      expect(scrub("Am Montag 12 Uhr ist es voll")).not_to be_changed
      expect(scrub("Im Sommer 30 Grad")).not_to be_changed
      expect(scrub("Im Jahr 2026")).not_to be_changed
      expect(scrub("In der Woche 3 Termine")).not_to be_changed
    end

    it "keeps 'Der Weg 5 Minuten'" do
      expect(scrub("Der Weg 5 Minuten zu Fuß")).not_to be_changed
    end
  end

  describe "IBAN" do
    include_examples "removed", [
      "DE89 3704 0044 0532 0130 00",
      "DE89370400440532013000",
      "de89 3704 0044 0532 0130 00",
      "DE89 3704 0044 0532 0130 00",
      "AT61 1904 3002 3457 3201",
      "NL91 ABNA 0417 1643 00",
      "CH93 0076 2011 6238 5295 7"
    ]

    it "keeps the rest of the sentence" do
      expect(scrubbed("Meine IBAN: DE89 3704 0044 0532 0130 00 bitte nutzen")).to eq("Meine IBAN: [entfernt] bitte nutzen")
    end

    it "removes the IBAN before the digits are read as a phone number" do
      expect(scrubbed("DE89 3704 0044 0532 0130 00 und 0821 123456")).to eq("[entfernt] und [entfernt]")
    end
  end

  describe "names after a salutation" do
    include_examples "removed", [
      "Herr Maier",
      "Herrn Maier",
      "Frau Dr. Schmidt",
      "Hr. Özdemir",
      "Fr. Müller",
      "Frau Prof. Dr. med. Weber",
      "Herr Dr.Schmidt",
      "Herr Müller-Schmidt",
      "Frau Anna Maria Schmidt",
      "Herr Walter von der Leyen",
      "Frau Bürgermeisterin Weber",
      "Herr Oberbürgermeister Dr. Reiter",
      "Familie Schneider",
      "Fam. Schneider",
      "Frl. Wagner",
      "Herr J. Meyer",
      "Dr. Schmidt",
      "Prof. Dr. Becker",
      "Herr O'Brien",
      "Frau Angela Merkel",
      "Dr. Angela Merkel",
      "Herr Lars-Eric Zimmermann"
    ]

    include_examples "removed inside a sentence", {
      "Herr Maier hat das gesagt." => "[entfernt] hat das gesagt.",
      "Das sagte Frau Dr. Schmidt gestern." => "Das sagte [entfernt] gestern.",
      "Mit Herrn Maier und Frau Schulz gesprochen" => "Mit [entfernt] und [entfernt] gesprochen"
    }

    it "stops at a common noun after the name" do
      expect(scrub("Familie Freizeit Angebote fehlen")).not_to be_changed
      expect(scrub("Familie Kinder Angebote fehlen")).not_to be_changed
      expect(scrub("Herr Stadtverwaltung Antwort bitte")).not_to be_changed
      expect(scrubbed("Familie Müller Kinder Angebote fehlen")).to eq("[entfernt] Kinder Angebote fehlen")
      expect(scrubbed("Frau Angela Merkel Freizeit Angebote")).to eq("[entfernt] Freizeit Angebote")
      expect(scrubbed("Herr Dr. Schmidt Spielplätze fehlen")).to eq("[entfernt] Spielplätze fehlen")
    end

    it "keeps words that only start like a salutation" do
      expect(scrub("Frauen und Männer")).not_to be_changed
      expect(scrub("Herrscher der Stadt")).not_to be_changed
      expect(scrub("Familienfreundlich bauen")).not_to be_changed
    end
  end

  describe "names from the first-name list" do
    include_examples "removed", [
      "Anna Berger",
      "Hans-Peter Müller",
      "Anna Maria Berger",
      "Anna von Berger",
      "Mehmet Yılmaz",
      "Özlem Demir",
      "Max Mustermann",
      "Thomas Müller-Lüdenscheidt",
      "Maria Anna",
      "Peter J. Schmidt"
    ]

    include_examples "removed inside a sentence", {
      "Anna Berger hat gefragt." => "[entfernt] hat gefragt.",
      "Ich habe mit Peter Lustig gesprochen." => "Ich habe mit [entfernt] gesprochen."
    }

    it "needs a capitalised word after the first name" do
      expect(scrub("Anna hat gesagt, es fehlt eine Ampel.")).not_to be_changed
      expect(scrub("max. 3 Stunden Parken")).not_to be_changed
    end

    it "does not touch words that contain a first name" do
      expect(scrub("Annabelle Ampel")).not_to be_changed
      expect(scrub("Janitor Dienst")).not_to be_changed
    end

    it "reads the list from the data file, so it can grow" do
      expect(described_class.first_names.size).to be >= 400
      expect(described_class.first_names).to include("Anna", "Özlem", "Hüseyin")
      expect(described_class.first_names).to all(match(/\A\p{Lu}/))
    end
  end

  describe "introductions and sign-offs" do
    include_examples "removed inside a sentence", {
      "Ich heiße Anna Berger und wohne hier." => "Ich heiße [entfernt] und wohne hier.",
      "Mein Name ist Schmidt." => "Mein Name ist [entfernt].",
      "Name: Maier" => "Name: [entfernt]",
      "Viele Grüße Anna" => "Viele Grüße [entfernt]",
      "Mit freundlichen Grüßen\nAnna Berger" => "Mit freundlichen Grüßen\n[entfernt]",
      "Es fehlt ein Radweg.\nMfG Müller\n" => "Es fehlt ein Radweg.\nMfG [entfernt]\n",
      "LG, Tim" => "LG, [entfernt]",
      "Ich bin Anna und wohne hier." => "Ich bin [entfernt] und wohne hier.",
      "ich bin Hans Schulz" => "ich bin [entfernt]"
    }

    it "keeps 'ich bin' without a listed first name" do
      expect(scrub("Ich bin Rentner und fahre oft Bus.")).not_to be_changed
    end

    it "keeps a greeting with a place or a sentence" do
      expect(scrub("Viele Grüße aus Augsburg")).not_to be_changed
      expect(scrub("Grüße an alle, es fehlt ein Radweg")).not_to be_changed
    end
  end

  describe "negatives" do
    [
      "Mehr Bänke am Spielplatz",
      "Linie 3 fährt zu selten",
      "Frauen und Männer",
      "im Jahr 2026",
      "3 Stunden",
      "Mehr Grün in der Stadt, besonders im Sommer.",
      "Die Buslinie 7 kommt nur alle 30 Minuten.",
      "Von 8 bis 12 Uhr ist die Straße gesperrt.",
      "Am 12.10.2026 war es laut.",
      "Preis 0,5 Euro pro Stunde",
      "Ca. 100-200 Meter bis zur Haltestelle",
      "Z.B. am Bahnhof oder u.a. am Markt",
      "Bitte mehr Platz für Fahrräder",
      "Der erste Platz im Wettbewerb",
      "Kinder brauchen Spielplätze, Ampeln und Zebrastreifen!",
      "50 % mehr Radwege",
      "Raum 12",
      ""
    ].each do |text|
      it "leaves #{text.inspect} unchanged" do
        result = scrub(text)
        expect(result.text).to eq(text)
        expect(result).not_to be_changed
      end
    end
  end

  describe "robustness" do
    it "treats nil as an empty text" do
      result = scrub(nil)
      expect(result.text).to eq("")
      expect(result).not_to be_changed
    end

    it "sees through zero-width characters inside a mail address" do
      expect(scrubbed("ma​x.mu­ster@web.de")).to eq("[entfernt]")
    end

    it "reads decomposed umlauts" do
      expect(scrubbed("Herr Müller")).to eq("[entfernt]")
    end

    it "survives invalid UTF-8" do
      broken = "Anna Berger \xFF ruft an".dup.force_encoding("UTF-8")
      expect(scrubbed(broken)).to eq("[entfernt]  ruft an")
    end

    it "is idempotent" do
      once = scrubbed("Anna Berger, Hauptstraße 12, 0821 123456, a@b.de, Herr Maier")
      expect(once).to eq("[entfernt], [entfernt], [entfernt], [entfernt], [entfernt]")
      again = scrub(once)
      expect(again.text).to eq(once)
      expect(again).not_to be_changed
    end

    it "removes several kinds in one text" do
      text = "Herr Maier, Hauptstr. 12, Tel. 0821 123456, maier@web.de, DE89 3704 0044 0532 0130 00"
      expect(scrubbed(text)).to eq("[entfernt], [entfernt], Tel. [entfernt], [entfernt], [entfernt]")
    end

    it "handles a long text without catastrophic backtracking" do
      text = ("Mehr Bänke am Spielplatz und weniger Autos in der Stadt " * 400) + "Anna Berger"
      result = nil
      expect { result = Timeout.timeout(5) { scrub(text) } }.not_to raise_error
      expect(result.text).to end_with("[entfernt]")
    end

    it "is frozen result data" do
      expect(scrub("x")).to be_frozen
    end
  end
end
