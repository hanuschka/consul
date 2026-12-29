require "rails_helper"

describe Kern::MapComponent, type: :component do
  let(:map_location) { create(:map_location, mappable: create(:projekt)) }

  it "asks the own address table where there is one" do
    create(:geocoding_address)

    render_inline(Kern::MapComponent.new(map_location: map_location))

    expect(page).to have_css("[data-controller='map'][data-map-address-search-url-value='/geocoding/addresses']")
  end

  it "leaves the search as it is without addresses" do
    render_inline(Kern::MapComponent.new(map_location: map_location))

    expect(page).to have_css("[data-controller='map']")
    expect(page).not_to have_css("[data-map-address-search-url-value]")
  end
end
