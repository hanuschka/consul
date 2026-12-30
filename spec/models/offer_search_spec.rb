require "rails_helper"
require Rails.root.join("db/migrate/20261222114206_add_keywords_to_offer_category_translations")

describe "Offer search" do
  let(:barrier_free) { create(:offer_category, :accessibility, name: "Barrierefrei") }

  before { allow(SearchDictionarySelector).to receive(:call).and_return("german") }

  def search(terms, **filters)
    OffersQuery.new(Offer.all, { search: terms, **filters }).call.map(&:title)
  end

  it "finds an offer by the name of one of its values" do
    create(:offer, title: "Saal am Markt", short_description: "<p>Großer Raum</p>",
                   categories: [create(:offer_category, :offer_type), create(:offer_category, :social_area),
                                barrier_free])
    create(:offer, title: "Werkstatt")

    expect(search("barrierefrei")).to eq ["Saal am Markt"]
  end

  it "finds every word form of a word" do
    %w[barrierefrei barrierefreie barrierefreier].each do |word|
      create(:offer, title: "Raum #{word}", short_description: "<p>Ein #{word} Zugang</p>")
    end

    %w[barrierefrei barrierefreie barrierefreier].each do |word|
      expect(search(word))
        .to contain_exactly("Raum barrierefrei", "Raum barrierefreie", "Raum barrierefreier")
    end
  end

  it "finds the offers of a value by its keywords as soon as they change" do
    create(:offer, title: "Saal am Markt", categories: [barrier_free])

    barrier_free.update!(keywords: "rollstuhlgerecht, stufenlos")
    expect(search("rollstuhlgerecht")).to eq ["Saal am Markt"]

    barrier_free.update!(keywords: "")
    expect(search("rollstuhlgerecht")).to be_empty
  end

  it "finds the offers of a renamed value under the new name only" do
    create(:offer, title: "Saal am Markt", categories: [barrier_free])

    barrier_free.update!(name: "Ebenerdig")

    expect(search("ebenerdig")).to eq ["Saal am Markt"]
    expect(search("barrierefrei")).to be_empty
  end

  it "finds the new values of an offer right after they changed" do
    offer = create(:offer, title: "Saal am Markt")

    offer.update!(category_ids: offer.category_ids + [barrier_free.id])

    expect(search("barrierefrei")).to eq ["Saal am Markt"]
  end

  it "finds word parts and small typos" do
    create(:offer, title: "Gruppenraum")
    create(:offer, title: "Saal", short_description: "<p>Der Zugang ist barrierefrei</p>")

    expect(search("Raum")).to eq ["Gruppenraum"]
    expect(search("barierefrei")).to eq ["Saal"]
  end

  it "lists matches in the title or a value before matches in the description" do
    create(:offer, title: "Lesecafé", short_description: "<p>Neben der Werkstatt</p>")
    create(:offer, title: "Werkstatt")

    expect(search("werkstatt")).to eq %w[Werkstatt Lesecafé]
  end

  it "lists a word part or a typo in the title before a whole word in the description" do
    create(:offer, title: "Atelier", short_description: "<p>Ein Raum im barrierefreien Hof</p>")
    create(:offer, title: "Gruppenraum")
    create(:offer, title: "Barrierefreier Treff")

    expect(search("Raum")).to eq %w[Gruppenraum Atelier]
    expect(search("barierefrei")).to eq ["Barrierefreier Treff", "Atelier"]
  end

  it "lists a match in a value first when another text of the offer says the same" do
    free = create(:offer_category, :costs, name: "Kostenlos")
    create(:offer, title: "Yoga", short_description: "<p>Heute kostenlos</p>")
    create(:offer, title: "Chor", costs: "Kostenlos", categories: [free])

    expect(search("kostenlos")).to eq %w[Chor Yoga]
  end

  it "keeps the filters a visitor ticked" do
    free = create(:offer_category, :costs, name: "kostenlos")
    paid = create(:offer_category, :costs, name: "kostenpflichtig")
    create(:offer, title: "Familiencafé", categories: [free])
    create(:offer, title: "Familienkurs", categories: [paid])

    expect(search("Familien", costs: [free.id])).to eq ["Familiencafé"]
  end

  it "finds an offer imported from a file by its values" do
    create(:offer_provider, name: "Sportverein Nord")
    create(:offer_category, :offer_type, name: "Sportkurs")
    create(:offer_category, :social_area, name: "Nord")
    barrier_free
    headers = Offers::CsvImport.headers(Offer::CategoryGroup.filled.to_a)
    row = headers.map do |header|
      { "Provider" => "Sportverein Nord", "Title" => "Schwimmen", "Short description" => "Im Hallenbad",
        "Offer type" => "Sportkurs", "Social area" => "Nord", "Accessibility" => "Barrierefrei" }[header]
    end
    content = CSV.generate(col_sep: ";") { |csv| csv << headers << row }

    expect(Offers::CsvImport.call(content, author: create(:administrator).user).created_count).to eq 1
    expect(search("barrierefrei")).to eq ["Schwimmen"]
  end

  it "finds offers indexed before the deploy by their values without saving them again" do
    offer = create(:offer, title: "Saal am Markt", categories: [barrier_free])
    offer.update_columns(tsv: nil, search_text: nil)

    ActiveRecord::Migration.suppress_messages do
      AddKeywordsToOfferCategoryTranslations.new.migrate(:down)
      AddKeywordsToOfferCategoryTranslations.new.migrate(:up)
    end

    expect(search("barrierefrei")).to eq ["Saal am Markt"]
  ensure
    [Offer::Category, Offer::Category::Translation].each(&:reset_column_information)
  end
end
