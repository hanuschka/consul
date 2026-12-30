require "rails_helper"

describe "Angebote category groups on the forms and public pages", type: :request do
  let(:admin) { create(:administrator).user }
  let(:sport) { create(:offer_category, :offer_type, name: "Sportkurs") }
  let(:north) { create(:offer_category, :social_area, name: "Nord") }
  let(:rooms) { create(:offer_category_group, name: "Raumart", required: true) }
  let!(:seminar) { create(:offer_category, group: rooms, name: "Seminarraum") }
  let!(:hall) { create(:offer_category, group: rooms, name: "Saal") }

  before do
    allow(Setting).to receive(:[]).and_call_original
    allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(admin)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def filter_titles
    page.css(".filter-box--group .filter-box--label").map { |label| label.text.squish }
  end

  def offer_attributes(category_ids)
    { translations_attributes: { "0" => { locale: "en", title: "Tagungshaus",
                                          short_description: "<p>Räume für Gruppen</p>" }},
      category_ids: ["", *category_ids] }
  end

  it "shows a new required group in both forms and rejects an offer without a value in it" do
    required_message = I18n.t("activerecord.errors.models.offer.category_required", category: "Raumart")

    get new_offer_path
    expect(page.at_css("fieldset[data-offer-kind='#{rooms.param_key}']").text)
      .to include("Raumart", "Seminarraum", "Saal")

    post offers_path, params: { offer: offer_attributes([sport.id, north.id]) }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(required_message)

    offer = create(:offer, categories: [sport, north, hall])
    get edit_adm_offers_offer_path(offer)
    expect(response.body).to include("Raumart")

    patch adm_offers_offer_path(offer), params: { offer: { category_ids: ["", sport.id, north.id] }}
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(required_message)
    expect(offer.reload.categories).to include hall
  end

  it "filters the overview by a value of the new group" do
    create(:offer, title: "Tagungshaus", categories: [sport, north, hall])
    create(:offer, title: "Werkstatt", categories: [sport, north, seminar])

    get offers_path
    expect(filter_titles).to include "Raumart"

    get offers_path(rooms.param_key => [hall.id])
    expect(page.css(".resources-list--inner .resource-item--title").map { |title| title.text.squish })
      .to eq ["Tagungshaus"]
  end

  it "shows the values of the groups added by an admin on the cards, in the configured order" do
    equipment = create(:offer_category_group, name: "Ausstattung")
    projector = create(:offer_category, group: equipment, name: "Beamer")
    children = create(:offer_category, :target_group, name: "Kinder")
    create(:offer, title: "Tagungshaus", categories: [sport, north, children, seminar, hall, projector])
    create(:offer, title: "Werkstatt", categories: [sport, north, seminar])
    others = Offer::CategoryGroup.where.not(id: equipment.id).ids
    Offer::CategoryGroup.order_groups([equipment.id, *others])

    get offers_path

    lines = page.css(".resources-list--inner .resource-item").to_h do |card|
      [card.at_css(".resource-item--title").text.squish,
       card.css(".offer-category-group").map { |line| line.text.squish }]
    end
    expect(lines["Tagungshaus"].first).to eq "Ausstattung: Beamer"
    expect(lines["Tagungshaus"].last).to start_with("Raumart: ").and include("Seminarraum", "Saal")
    expect(lines["Tagungshaus"].size).to eq 2
    expect(lines["Werkstatt"]).to eq ["Raumart: Seminarraum"]
  end

  def public_form_groups
    page.css("fieldset[data-offer-kind] legend").map { |legend| legend.xpath("text()").text.squish }
  end

  def admin_form_groups(names)
    page.css(".kern-title--small").map { |title| title.text.squish.delete_suffix("*").strip } & names
  end

  it "follows the configured order and names in the filters, the forms and on the detail page" do
    children = create(:offer_category, :target_group, name: "Kinder")
    offer = create(:offer, categories: [sport, north, hall, children])
    social_area = north.group
    social_area.update!(name: "Stadtteil")
    others = Offer::CategoryGroup.where.not(id: social_area.id).ids
    Offer::CategoryGroup.order_groups([social_area.id, *others])

    get offers_path
    expect(filter_titles.first(2)).to eq ["Stadtteil", "Offer type"]

    get edit_offer_path(offer)
    expect(public_form_groups).to eq ["Stadtteil", "Offer type", "Target group", "Raumart"]

    get edit_adm_offers_offer_path(offer)
    expect(admin_form_groups(["Stadtteil", "Offer type", "Target group", "Raumart"]))
      .to eq ["Stadtteil", "Offer type", "Target group", "Raumart"]

    get offer_path(offer)
    facts = page.css(".offer-hero--fact").map { |fact| fact.text.squish }
    expect(facts.first).to include("Stadtteil", "Nord")
    expect(facts.last).to include("Raumart", "Saal")
  end

  it "leaves out a group without values" do
    create(:offer_category_group, name: "Ausstattung")
    create(:offer, categories: [sport, north, hall])

    get new_offer_path
    expect(response.body).not_to include("Ausstattung")

    get offers_path
    expect(response.body).not_to include("Ausstattung")
  end
end
