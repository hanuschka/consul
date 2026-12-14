require "rails_helper"

describe Offers::TableComponent, type: :component do
  let(:offer_type) { create(:offer_category, :offer_type, name: "Sportkurs") }
  let(:north) { create(:offer_category, :social_area, name: "Nord") }

  def render_table(offers, **options)
    categories_by_kind = Offer::Category.includes(:translations).group_by(&:kind)
    with_request_url("/offers") do
      render_inline(Offers::TableComponent.new(offers: offers, categories_by_kind: categories_by_kind,
                                               caption: "Liste der Angebote", **options))
    end
  end

  def column_headers
    page.all("thead th").map { |th| th.text.strip }
  end

  def row_cells(title)
    row = page.find("tbody tr", text: title)
    row.all("th, td").map { |cell| cell.text.strip }
  end

  it "shows title, provider, one column per filled category group and the location" do
    offer = create(:offer, title: "Schwimmen", provider: create(:offer_provider, name: "TSV Nord"),
                           categories: [offer_type, north])

    render_table([offer])

    expect(column_headers).to eq ["Offer", "Provider", "Offer type", "Social area", "Location"]
    expect(row_cells("Schwimmen")).to eq ["Schwimmen", "TSV Nord", "Sportkurs", "Nord", "On site"]
    expect(page).to have_link "Schwimmen"
    expect(page).to have_css "caption", text: "Liste der Angebote", visible: :all
  end

  it "lists every value of a group with several values" do
    south = create(:offer_category, :social_area, name: "Süd")
    offer = create(:offer, title: "Lesecafé", categories: [offer_type, north, south])

    render_table([offer])

    expect(row_cells("Lesecafé")).to include "Nord, Süd"
  end

  it "adds a column as soon as a category group gets its first category" do
    offer = create(:offer, title: "Schwimmen", categories: [offer_type, north])

    render_table([offer])
    expect(column_headers).not_to include "Target group"

    children = create(:offer_category, :target_group, name: "Kinder")
    offer.categories << children
    render_table([offer.reload])

    expect(column_headers)
      .to eq ["Offer", "Provider", "Offer type", "Target group", "Social area", "Location"]
    expect(row_cells("Schwimmen")).to include "Kinder"
  end

  it "leaves the cell empty when an offer has no value in a group" do
    create(:offer_category, :target_group, name: "Kinder")
    lesecafe = create(:offer, title: "Lesecafé", categories: [offer_type, north])
    swimming = create(:offer, title: "Schwimmen", categories: [offer_type, north])

    render_table([lesecafe, swimming])

    expect(page.all("tbody tr").size).to eq 2
    expect(row_cells("Lesecafé")).to eq ["Lesecafé", "", "Sportkurs", "", "Nord", "On site"]
  end

  it "names the column of every cell in its class, not in a data attribute" do
    create(:offer_category, :target_group, name: "Kinder")
    offer = create(:offer, title: "Lesecafé", categories: [offer_type, north])

    render_table([offer])

    cells = page.find("tbody tr", text: "Lesecafé").all("td")
    expect(cells.map { |td| td[:class].split.grep(/\A-/).first })
      .to eq %w[-provider -category-offer-type -category-target-group -category-social-area -location-type]
    expect(cells.map { |td| td[:class].split }).to all(include("resources-table--cell"))
    expect(page).not_to have_css("[data-label]")
  end

  it "notes an unpublished offer in its title cell" do
    offer = create(:offer, title: "Lesecafé", categories: [offer_type, north], deactivated_at: Time.current)

    render_table([offer])

    expect(page.find("tbody th")).to have_text "Deactivated"
    expect(page).to have_css("tbody th.resources-table--cell span.resources-table--note.offers-table--state",
                             text: "Deactivated")
  end

  it "sorts by the title, ascending first, and marks the sorted head" do
    offer = create(:offer, title: "Schwimmen", categories: [offer_type, north])

    render_table([offer], current_order: "title")

    head = page.find("thead th.resources-table--head.-title")
    expect(head["aria-sort"]).to eq "ascending"
    expect(head[:class].split).to include("-sorted")
    title = I18n.t("custom.list_views.sort_by", column: "Offer")
    expect(head).to have_css("a.resources-table--sort[title='#{title}'] i.fas.fa-sort-up")
    expect(page).not_to have_css("th[aria-sort]", text: "Provider")
    expect(page).not_to have_css("th a.resources-table--sort", text: "Provider")
  end

  it "shows the title head with an unsorted icon while the table is not sorted by it" do
    create(:offer, title: "Schwimmen", categories: [offer_type, north])

    render_table(Offer.all)

    expect(page).to have_css("thead th.resources-table--head a.resources-table--sort i.fas.fa-sort", text: "")
    expect(page).not_to have_css("thead th[aria-sort]")
  end

  it "keeps the table semantics for screen readers" do
    create(:offer, title: "Schwimmen", categories: [offer_type, north])
    render_table(Offer.all)

    expect(page).to have_css("table[role=table]")
    expect(page).to have_css("thead[role=rowgroup] tr[role=row] th[role=columnheader]", count: 5)
    expect(page).to have_css("tbody[role=rowgroup] tr[role=row] th[role=rowheader]", count: 1)
    expect(page).to have_css("tbody tr[role=row] td[role=cell]", count: 4)
  end

  it "shows the online location of an offer" do
    offer = create(:offer, title: "Online-Kurs", location_type: "online", categories: [offer_type, north])

    render_table([offer])

    expect(row_cells("Online-Kurs").last).to eq "Online"
  end
end
