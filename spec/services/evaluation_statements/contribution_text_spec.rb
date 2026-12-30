require "rails_helper"

describe EvaluationStatements::ContributionText do
  def text_of(description, title: "Spielplatz")
    described_class.new(build(:proposal, title: title, description: description))
  end

  it "keeps paragraphs, line breaks and list items on lines of their own" do
    html = "<p>Der Platz ist<strong> zu\n klein</strong>.</p><p>Zweitens:<br>Lärm</p>" \
           "<ul><li>Bänke</li><li>Schatten</li></ul>"

    expect(text_of(html).text).to eq("Der Platz ist zu klein.\nZweitens:\nLärm\nBänke\nSchatten")
  end

  it "keeps the line breaks of plain text" do
    expect(text_of("Erstens Bänke\r\n\r\n  Zweitens   Schatten").text)
      .to eq("Erstens Bänke\nZweitens Schatten")
  end

  it "resolves entities and drops scripts" do
    expect(text_of("<p>Rad &amp; Fuß&nbsp;&lt; 3 m</p><script>alert(1)</script>").text)
      .to eq("Rad & Fuß < 3 m")
  end

  it "keeps what follows an address in angle brackets" do
    expect(text_of("Mail an <max@example.org> bitte. Es fehlt Licht.").text)
      .to eq("Mail an bitte. Es fehlt Licht.")
    expect(text_of("Siehe <https://example.org/a> dort fehlt eine Bank.").text)
      .to eq("Siehe dort fehlt eine Bank.")
  end

  it "is empty for an image or spaces alone" do
    expect(text_of("<p>&nbsp;</p><img src='x.png'>").text).to eq("")
  end

  it "has no title for a comment and reads its body" do
    contribution = EvaluationStatements::ContributionText.new(build(:comment, body: "Gute Idee!"))

    expect(contribution.title).to be_nil
    expect(contribution.text).to eq("Gute Idee!")
  end

  describe "#digest" do
    it "changes with the text and with the title" do
      texts = [text_of("Mehr Bänke"), text_of("Weniger Bänke"), text_of("Mehr Bänke", title: "Park")]
      digests = texts.map(&:digest)

      expect(digests.uniq.size).to eq(3)
    end

    it "stays the same when only the markup changes" do
      expect(text_of("<p>Mehr <b>Bänke</b></p>").digest).to eq(text_of("Mehr Bänke").digest)
    end

    it "is the same for a reader in another language" do
      proposal = create(:proposal, title: "Spielplatz", description: "Mehr Bänke")
      Globalize.with_locale(:en) { proposal.update!(title: "Playground", description: "More benches") }
      default_digest = EvaluationStatements::ContributionText.new(Proposal.find(proposal.id)).digest

      other = I18n.with_locale(I18n.default_locale == :en ? :de : :en) do
        EvaluationStatements::ContributionText.new(Proposal.find(proposal.id)).digest
      end

      expect(other).to eq(default_digest)
    end
  end

  it "reads a contribution that exists only in another language" do
    proposal = Globalize.with_locale(:fr) do
      create(:proposal, title: "Aire de jeux", description: "Plus de bancs")
    end

    expect(EvaluationStatements::ContributionText.new(Proposal.find(proposal.id)).text).to eq("Plus de bancs")
  end

  it "keeps to the citizen's own wording when a translation is added" do
    proposal = Globalize.with_locale(:fr) do
      create(:proposal, title: "Aire de jeux", description: "Plus de bancs")
    end
    travel(1.minute) do
      Globalize.with_locale(I18n.default_locale) do
        proposal.update!(title: "Spielplatz", description: "Mehr Bänke")
      end
    end

    contribution = EvaluationStatements::ContributionText.new(Proposal.find(proposal.id))

    expect(contribution.text).to eq("Plus de bancs")
    expect(contribution.title).to eq("Aire de jeux")
  end
end
