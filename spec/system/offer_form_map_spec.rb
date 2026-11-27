require "rails_helper"

describe "Offer form in the browser", type: :system do
  let(:admin) { create(:administrator).user }
  let(:toolbar_button) { ".offer-form .leaflet-pm-toolbar .leaflet-buttons-control-button" }

  # The address search runs in the browser against the map search service.
  # Answer it from the spec so no request leaves the machine.
  def answer_address_search_with(results)
    page.execute_script(<<~JS)
      window.addressSearches = [];
      window.fetch = function(url) {
        window.addressSearches.push(String(url));

        return Promise.resolve(new Response(#{results.to_json.to_json},
                                            { headers: { "Content-Type": "application/json" } }));
      };
    JS
  end

  def marker_coordinates
    features = JSON.parse(find("[data-features-input-for]", visible: false).value.presence || "{}")["features"]

    features.to_a.map { |feature| feature["geometry"]["coordinates"] }
  end

  # The hidden field is filled by a script, so wait for it like Capybara waits for elements.
  def expect_marker_at(*coordinates)
    page.document.synchronize do
      unless marker_coordinates == coordinates
        raise Capybara::ExpectationNotMet, "expected the marker at #{coordinates}, got #{marker_coordinates}"
      end
    end
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    create(:offer_category, :offer_type, name: "Kurs")
    create(:offer_category, :social_area, name: "Nord")
    login_as(admin)
    visit new_offer_path
    expect(page).to have_css(toolbar_button, minimum: 1)
  end

  it "shows no cancel action before a marker is being placed" do
    expect(page).not_to have_css(".offer-form .leaflet-pm-actions-container .leaflet-pm-action")
  end

  it "gives every button of the map toolbar an accessible name and a tooltip" do
    buttons = all(toolbar_button)

    expect(buttons.map { |button| button["aria-label"] })
      .to contain_exactly("Marker zeichnen", "Auswahlmodus", "Karte zurücksetzen")
    expect(buttons.map { |button| button["title"] }).to eq(buttons.map { |button| button["aria-label"] })
  end

  it "words the marker hint without addressing the user" do
    find(".offer-form .map_location").hover

    expect(page).to have_css(".leaflet-tooltip", text: "Marker per Klick platzieren")
  end

  it "places the marker at the address typed into the address field" do
    answer_address_search_with([{ lat: "50.9279", lon: "11.5892", display_name: "Löbdergraben 12, 07743 Jena",
                                  boundingbox: ["50.9278", "50.9280", "11.5891", "11.5893"] }])

    fill_in Offer.human_attribute_name(:address), with: "Löbdergraben 12, 07743 Jena"
    find("body").send_keys(:tab)

    expect_marker_at([11.5892, 50.9279])
    expect(page.evaluate_script("window.addressSearches.length")).to eq 1
    expect(page).not_to have_css("[data-address-status-for] .form-error.is-visible")
  end

  it "still lets the user move the marker by hand after the address placed it" do
    answer_address_search_with([{ lat: "50.9279", lon: "11.5892", display_name: "Löbdergraben 12, 07743 Jena",
                                  boundingbox: ["50.9278", "50.9280", "11.5891", "11.5893"] }])
    fill_in Offer.human_attribute_name(:address), with: "Löbdergraben 12, 07743 Jena"
    find("body").send_keys(:tab)
    expect_marker_at([11.5892, 50.9279])

    find(".offer-form .map_location").click(x: 80, y: 80)

    page.document.synchronize do
      if marker_coordinates.size != 1 || marker_coordinates == [[11.5892, 50.9279]]
        raise Capybara::ExpectationNotMet, "expected one marker at a new position, got #{marker_coordinates}"
      end
    end
  end

  it "leaves the marker alone and says so when the address is not found" do
    answer_address_search_with([{ lat: "50.9279", lon: "11.5892", display_name: "Löbdergraben 12, 07743 Jena",
                                  boundingbox: ["50.9278", "50.9280", "11.5891", "11.5893"] }])
    fill_in Offer.human_attribute_name(:address), with: "Löbdergraben 12, 07743 Jena"
    find("body").send_keys(:tab)
    expect_marker_at([11.5892, 50.9279])

    answer_address_search_with([])
    fill_in Offer.human_attribute_name(:address), with: "Nirgendwoweg 999"
    find("body").send_keys(:tab)

    expect(page).to have_css("[data-address-status-for] .form-error.is-visible",
                             text: I18n.t("custom.offers.form.address_not_found"))
    expect(marker_coordinates).to eq [[11.5892, 50.9279]]
  end

  it "announces the short description as a required field" do
    label = "#{Offer.human_attribute_name(:short_description)} #{I18n.t("custom.offers.form.required")}"

    expect(page).to have_css(".offer-form .ck-editor__editable[aria-required='true'][aria-label='#{label}']")
  end
end
