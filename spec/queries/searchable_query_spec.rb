require "rails_helper"

describe SearchableQuery do
  before { allow(SearchDictionarySelector).to receive(:call).and_return("german") }

  def names(terms)
    Projekt.search(terms).map(&:name)
  end

  it "finds typos and word parts but needs every word" do
    create(:projekt, name: "Spielplatz am Stadtpark")
    create(:projekt, name: "Radweg an der Ach")
    create(:projekt, name: "Partizipation im Quartier")

    expect(names("Spilplatz")).to eq ["Spielplatz am Stadtpark"]
    expect(names("Park")).to eq ["Spielplatz am Stadtpark"]
    expect(names("Platz")).to eq ["Spielplatz am Stadtpark"]
    expect(names("Stadtp")).to eq ["Spielplatz am Stadtpark"]
    expect(names("Spilplatz Stadtpark")).to eq ["Spielplatz am Stadtpark"]
    expect(names("Spilplatz Schwimmbad")).to be_empty
  end

  it "ranks a whole word before a word part" do
    create(:projekt, name: "Radweg an der Ach")
    create(:projekt, name: "Weg am Fluss")

    expect(names("Weg")).to eq ["Weg am Fluss", "Radweg an der Ach"]
  end

  it "ranks by the number of words found in the title first" do
    create(:proposal, title: "Bänke", description: "<p>Ein neuer Spielplatz im Park</p>")
    create(:proposal, title: "Kinderspielplatz", description: "<p>Neben dem Park</p>")
    create(:proposal, title: "Parkspielplätze", description: "<p>Für alle</p>")

    expect(Proposal.search("Spielplatz").map(&:title).last).to eq "Bänke"
    expect(Proposal.search("Spielplatz Park").map(&:title))
      .to eq ["Parkspielplätze", "Kinderspielplatz", "Bänke"]
  end

  it "ignores stop words but finds nothing for a short stop word alone" do
    create(:projekt, name: "Spielplatz am Stadtpark")

    expect(names("Spielplatz und Stadtpark")).to eq ["Spielplatz am Stadtpark"]
    expect(names("am")).to be_empty
  end

  it "matches a short word only at a word start" do
    create(:projekt, name: "Kita Sonnenschein")

    expect(names("Ki")).to eq ["Kita Sonnenschein"]
    expect(names("ta")).to be_empty
  end

  it "treats any input as plain text" do
    create(:projekt, name: "Spielplatz am Stadtpark")

    expect(names(["Spielplatz"])).to eq ["Spielplatz am Stadtpark"]
    expect(names({ "word" => "Stadtpark" })).to be_empty
    expect(names(nil)).to be_empty
    expect(names("%")).to be_empty
    expect(names("___")).to be_empty
    expect(names("(Spielplatz) c++ [x a.b* \\")).to be_empty
    expect(names("ʹ><asdf")).to be_empty
    expect(names("x＇><asdf")).to be_empty
    expect(names("a′b ˈtest ŉ")).to be_empty
    expect(names("Spielplatz ʹ")).to eq ["Spielplatz am Stadtpark"]
  end

  it "returns a relation shaped like the pg_search scope" do
    create(:projekt, name: "Spielplatz am Stadtpark")

    scope = Projekt.search("Spielplatz")

    expect(scope.count).to eq 1
    expect(scope.exists?).to be true
    expect(scope.unscope(:select, :order).select(:id).to_a.size).to eq 1
  end
end
