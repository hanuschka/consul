require "rails_helper"

describe "Angebote search on the overview", type: :request do
  before do
    allow(SearchDictionarySelector).to receive(:call).and_return("german")
    allow(Setting).to receive(:[]).and_call_original
    allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def listed_titles
    page.css(".resources-list--inner .resource-item--title").map { |title| title.text.squish }
  end

  def pin(offer, longitude)
    offer.create_map_location!(
      latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
      features: { type: "FeatureCollection",
                  features: [{ type: "Feature", geometry: { type: "Point", coordinates: [longitude, 50.9] },
                               properties: {}}] }
    )
  end

  it "sorts by relevance while searching and lets the visitor choose another order" do
    create(:offer, title: "Lesecafé", short_description: "<p>Neben der Werkstatt</p>")
    create(:offer, title: "Werkstatt")
    create(:offer, title: "Atelier")

    get offers_path(search: "werkstatt")
    expect(listed_titles).to eq %w[Werkstatt Lesecafé]

    get offers_path(search: "werkstatt", order: "title")
    expect(listed_titles).to eq %w[Lesecafé Werkstatt]

    get offers_path
    expect(listed_titles).to eq %w[Atelier Lesecafé Werkstatt]
  end

  it "finds an offer by its value without ticking its filter" do
    barrier_free = create(:offer_category, :accessibility, name: "Barrierefrei")
    create(:offer, title: "Saal am Markt", categories: [barrier_free])
    create(:offer, title: "Werkstatt")

    get offers_path(search: "barrierefrei")

    expect(listed_titles).to eq ["Saal am Markt"]
    expect(page.at_css("input[name='accessibility[]'][value='#{barrier_free.id}']")["checked"]).to be_nil
  end

  it "shows the same offers on the map as in the list" do
    pin(create(:offer, title: "Werkstatt"), 11.6)
    pin(create(:offer, title: "Lesecafé"), 11.7)

    get offers_path(search: "werkstatt")

    markers = JSON.parse(page.at_css(".js-offers-map-container")["data-markers"])
    expect(markers["features"].map { |feature| feature["properties"]["title"] }).to eq listed_titles
  end
end
