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

  it "shows the values of a group added by an admin in the preview of the card" do
    group = create(:offer_category_group, name: "Raumart")
    create(:offer_category, group: group, name: "Saal")
    visit new_offer_path
    fieldset = find("fieldset[data-offer-kind='#{group.param_key}']")
    expect(page).to have_css(".js-offer-preview-group", visible: :hidden)

    fieldset.find("label", text: "Saal").click
    expect(page).to have_css(".js-offer-preview-group", text: "Raumart: Saal")

    fieldset.find("label", text: "Saal").click
    expect(page).to have_no_css(".js-offer-preview-group", visible: :visible)
  end

  it "shows no cancel action before a marker is being placed" do
    expect(page).not_to have_css(".offer-form .leaflet-pm-actions-container .leaflet-pm-action")
  end

  # The hint of a knob is drawn by custom/map_hints.js from its name, in place of the
  # title box of the browser.
  it "gives every button of the map toolbar an accessible name and a hint" do
    buttons = all(toolbar_button)

    expect(buttons.map { |button| button["aria-label"] }).to contain_exactly("Marker setzen")
    expect(buttons.map { |button| button["data-dt-hint"] }).to eq(buttons.map { |button| button["aria-label"] })
    expect(buttons.map { |button| button["title"] }).to all(be_blank)
  end

  it "shows no words at the pointer while the marker is being placed" do
    find(".offer-form .map_location").hover

    expect(page).not_to have_css(".leaflet-tooltip", text: /\S/)
  end

  it "places the marker at the address typed into the address field" do
    answer_address_search_with([{ lat: "50.9279", lon: "11.5892", display_name: "Löbdergraben 12, 07743 Jena",
                                  boundingbox: ["50.9278", "50.9280", "11.5891", "11.5893"] }])

    fill_in Offer.human_attribute_name(:address), with: "Löbdergraben 12, 07743 Jena"
    find("body").send_keys(:tab)

    expect_marker_at([11.5892, 50.9279])
    expect(page.evaluate_script("window.addressSearches.length")).to eq 1
    expect(page).to have_css(".offer-form--nav a.-complete[href='#offer-form-location']")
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

  it "counts the required entries while the form is filled in and shows them in the preview" do
    note = ->(name) { ".offer-form--nav a[href='#offer-form-#{name}'] .js-offer-form-progress-note" }
    head = ".offer-form--side .js-offer-form-required-head"

    expect(page).to have_css(note.call("offer"), visible: :all,
                                                 exact_text: I18n.t("custom.offers.form.progress.missing", count: 2))
    expect(page).to have_css(head, text: I18n.t("custom.offers.form.progress.head.missing", count: 4))

    find(".offer-form input.offer-form--title-input").set("Schwimmkurs")
    find(".offer-form .ck-editor__editable").set("Im Hallenbad")
    check "Kurs", allow_label_click: true
    check "Nord", allow_label_click: true

    %w[offer categories].each do |name|
      expect(page).to have_css(note.call(name), visible: :all, exact_text: I18n.t("custom.offers.form.progress.complete"))
    end
    expect(page).to have_css(".offer-form--nav a.offer-form--step.-complete", count: 2)
    expect(page).to have_css(head, text: I18n.t("custom.offers.form.progress.head.complete"))
    expect(page).to have_css(".offer-form--side li[data-offer-required-item].-done", count: 4)
    expect(page).to have_css("#offer-form-title-counter", text: "11 / 80")

    preview = ".offer-form--preview"
    expect(page).to have_css("#{preview} .resource-item--title", text: "Schwimmkurs", visible: :all)
    expect(page).to have_css("#{preview} .js-offer-preview-tags", text: "Kurs", visible: :all)
    expect(page).to have_css("#{preview} .js-offer-preview-areas-names", text: "Nord", visible: :all)
  end

  it "ticks an optional section in the overview as soon as something in it is filled in" do
    step = ".offer-form--nav a[href='#offer-form-contact']"
    note = ->(key) { have_css("#{step} .js-offer-form-progress-note", visible: :all,
                                                                     exact_text: I18n.t("custom.offers.form.progress.#{key}")) }

    expect(page).to note.call("optional")
    expect(page).not_to have_css("#{step}.-complete")

    fill_in Offer.human_attribute_name(:contact_name), with: "Frau Muster"

    expect(page).to note.call("filled")
    expect(page).to have_css("#{step}.-complete")

    fill_in Offer.human_attribute_name(:contact_name), with: ""

    expect(page).to note.call("optional")
    expect(page).not_to have_css("#{step}.-complete")
  end

  it "hides address and map for an offer that takes place only online" do
    choose I18n.t("custom.offers.location_types.online"), allow_label_click: true

    expect(page).not_to have_field Offer.human_attribute_name(:address)
    expect(page).not_to have_css(".offer-form .map_location")
    expect(page).to have_css(".js-offer-form-online-note", text: I18n.t("custom.offers.form.hints.online"))

    choose I18n.t("custom.offers.location_types.hybrid"), allow_label_click: true

    expect(page).to have_field Offer.human_attribute_name(:address)
    expect(page).to have_css(".offer-form .map_location")
  end

  it "offers the matches to choose from when an address is found more than once" do
    answer_address_search_with([
      { lat: "50.9279", lon: "11.5892", display_name: "Marktplatz 1, Jena", name: "",
        address: { road: "Marktplatz", house_number: "1", postcode: "07743", city: "Jena", state: "Thüringen" },
        boundingbox: ["50.9278", "50.9280", "11.5891", "11.5893"] },
      { lat: "50.6000", lon: "11.0000", display_name: "Marktplatz 1, Weimar", name: "",
        address: { road: "Marktplatz", house_number: "1", postcode: "99423", city: "Weimar", state: "Thüringen" },
        boundingbox: ["50.5999", "50.6001", "10.9999", "11.0001"] }
    ])

    find_field(Offer.human_attribute_name(:address)).set("Marktplatz 1").send_keys(:enter)

    expect(page).to have_css("#offer-form-address-suggestions li[role=option]", count: 2)
    expect_marker_at([11.5892, 50.9279])

    find_field(Offer.human_attribute_name(:address)).send_keys(:down, :down, :enter)

    expect(page).not_to have_css("#offer-form-address-suggestions li")
    expect(page).to have_field Offer.human_attribute_name(:address), with: "Marktplatz 1, 99423 Weimar"
    expect_marker_at([11.0, 50.6])
    expect(page.evaluate_script("window.addressSearches.length")).to eq 1
  end

  it "writes the chosen days and times into the times field" do
    days = I18n.t("date.abbr_day_names")
    times = ".offer-form textarea.js-offer-form-times-text"

    find("label.offer-form--chip.-day", text: days[2], exact_text: true).click
    find("label.offer-form--chip.-day", text: days[4], exact_text: true).click
    page.execute_script(<<~JS)
      [["#offer-form-time-from", "15:00"], ["#offer-form-time-to", "17:00"]].forEach(function(pair) {
        var input = document.querySelector(pair[0]);
        input.value = pair[1];
        input.dispatchEvent(new Event("input", { bubbles: true }));
        input.dispatchEvent(new Event("change", { bubbles: true }));
      });
    JS

    range = I18n.t("custom.offers.form.times.range", from: "15:00", to: "17:00")
    expected = "#{days[2]}, #{days[4]}#{I18n.t("custom.offers.form.times.separator")}#{range}"
    expect(find(times).value).to eq expected

    check I18n.t("custom.offers.form.times.by_arrangement_label"), allow_label_click: true

    expect(find(times).value).to eq I18n.t("custom.offers.form.times.by_arrangement")
    expect(page).to have_css(".js-offer-form-day:disabled", count: 7, visible: :all)
  end

  it "fills the costs from the choice and keeps a typed amount" do
    costs = ".offer-form textarea.js-offer-form-costs-text"

    choose I18n.t("custom.offers.form.costs.free"), allow_label_click: true
    expect(find(costs, visible: :all).value).to eq I18n.t("custom.offers.form.costs.free_text")

    choose I18n.t("custom.offers.form.costs.paid"), allow_label_click: true
    find(costs).set("5 € pro Termin")
    choose I18n.t("custom.offers.form.costs.free"), allow_label_click: true
    choose I18n.t("custom.offers.form.costs.paid"), allow_label_click: true

    expect(find(costs).value).to eq "5 € pro Termin"
  end

  it "shows the registration field only once registration is required" do
    expect(page).not_to have_field Offer.human_attribute_name(:registration)

    check I18n.t("custom.offers.form.registration_switch"), allow_label_click: true

    expect(page).to have_field Offer.human_attribute_name(:registration)
  end

  it "takes over the contact of the last offer of the chosen provider" do
    provider = create(:offer_provider, name: "Volkshochschule")
    create(:offer, provider: provider, contact_name: "Maria Muster", contact_email: "maria@vhs.example")
    visit new_offer_path

    expect(page).not_to have_css(".js-offer-form-fill")
    find(".offer-form--side select.js-offer-form-provider").select("Volkshochschule")
    fill = find("button.js-offer-form-fill", text: I18n.t("custom.offers.form.fill_contact"))
    expect(fill).to have_css(".js-offer-form-fill-source", text: Offer.last.title)
    fill.click

    expect(page).to have_field Offer.human_attribute_name(:contact_name), with: "Maria Muster"
    expect(page).to have_field Offer.human_attribute_name(:contact_email), with: "maria@vhs.example"
  end

  it "offers the address field as the only address input of the location" do
    expect(page).to have_field Offer.human_attribute_name(:address)
    expect(page).not_to have_css(".offer-form .leaflet-control-geosearch input", visible: :visible)
  end

  it "announces the short description as a required field" do
    label = "#{Offer.human_attribute_name(:short_description)} #{I18n.t("custom.offers.form.required")}"

    expect(page).to have_css(".offer-form .ck-editor__editable[aria-required='true'][aria-label='#{label}']")
  end
end
