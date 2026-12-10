require "rails_helper"

# A phase with places in the new design (galerie/ort-von-interesse, 09.12.2026): the places
# as a list with the map, the newest first, ten of them open and the rest behind "Weitere
# Orte zeigen". The list is in the page and shown on request: a button beside the category
# buttons brings it up. The category buttons start with "Alle", tell which of them are
# pressed and filter list and map alike. Each row carries the thumbs of its place.
describe "The places of a phase", type: :request do
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:fountain) { category("Trinkbrunnen", "#1f6feb", "tint") }
  let(:shade) { category("Schattenplatz", "#2e7d32", "tree") }
  let(:point) do
    { "type" => "FeatureCollection",
      "features" => [{ "type" => "Feature", "properties" => {},
                       "geometry" => { "type" => "Point", "coordinates" => [11.589, 50.928] } }] }
  end

  # A saved map location asks a geocoder on the web for its address.
  before { allow(Geocoder).to receive(:search).and_return([]) }

  def category(name, color, icon)
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: name, color: color, icon: icon)
  end

  def place(category = nil, at: Time.current, **attributes)
    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), projekt_point_of_interest_category: category, created_at: at,
      map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15, features: point },
      **attributes
    )
  end

  def setting(key, value)
    phase.settings.find_or_initialize_by(key: key).update!(value: value)
  end

  def text(key, **options)
    I18n.t("custom.projekt_point_of_interest_pins.#{key}", **options)
  end

  def phase_page(**params)
    get page_path(projekt.page.slug, projekt_phase_id: phase.id, **params)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  def titles(node)
    node.all(".dt-place--show").map { |button| button.text.split(",").first.strip }
  end

  describe "the list" do
    it "is brought up by a button beside the category buttons that names what it opens" do
      place(fountain, title: "Brunnen am Rathausplatz")

      page = phase_page
      button = page.find(".projekt-point-of-interest-toolbar > button.js-dt-places-toggle")

      expect(button.text.strip).to eq text("list.show")
      expect(button["aria-expanded"]).to eq "false"
      expect(button["data-show"]).to eq text("list.show")
      expect(button["data-hide"]).to eq text("list.hide")
      expect(page).to have_css(".dt-places:not(.-list-open) > ##{button["aria-controls"]}.dt-places--list")
    end

    it "stands with the category buttons in the companion of the map, for its larger view" do
      place(fountain, title: "Brunnen am Rathausplatz")

      frame = phase_page.find(".projekt-footer--inner[data-map-companion]")

      expect(frame).to have_css("> .projekt-point-of-interest-toolbar .js-dt-places-chip")
      expect(frame).to have_css("> .dt-places > .dt-places--list")
      expect(frame).to have_css("> .dt-places > .dt-places--map")
    end

    it "stands with the map and shows the newest place first" do
      place(fountain, title: "Brunnen am Rathausplatz", at: 3.days.ago)
      place(shade, title: "Linde am Markt", address: "Markt 1", at: 2.days.ago)
      newest = place(fountain, title: "Brunnen im Stadtpark", at: 1.day.ago)

      places = phase_page.find(".projekt-footer--inner > .dt-places")
      list = places.find(".dt-places--list > section.dt-places-list")

      expect(places).to have_css(".dt-places--map .map")
      expect(list).to have_css("h3#dt-places-heading", exact_text: text("list.heading", count: 3))
      expect(titles(list)).to eq ["Brunnen im Stadtpark", "Linde am Markt", "Brunnen am Rathausplatz"]
      expect(list.first("li.dt-place")["data-pin-id"]).to eq newest.id.to_s
      expect(list.first("li.dt-place")["data-refresh-url"]).to eq json_data_projekt_point_of_interest_pin_path(newest)
      expect(list.first("li.dt-place")[:style]).to include "--place-color: #1f6feb"
      expect(list.first("li.dt-place")).to have_css(".dt-place--icon i.fa-tint")
      expect(list).to have_css(".dt-place--meta", exact_text: "Schattenplatz · Markt 1")
      expect(list).to have_css(".dt-place--show .show-for-sr", text: text("list.show_on_map"), count: 3)
    end

    it "calls a place without a name by its category" do
      place(shade)
      place

      list = phase_page.find(".dt-places-list")

      expect(titles(list)).to match_array ["Schattenplatz", I18n.t("custom.map.popup.place")]
      expect(list).not_to have_css(".dt-place--meta")
    end

    it "shows the text of a place with a way to read all of it" do
      pin = place(fountain, title: "Brunnen", description: "Trinkwasser von April bis Oktober.", created_by_staff: true)

      row = phase_page.find("li.dt-place")

      expect(row).to have_css("p#dt-place-text-#{pin.id}", exact_text: "Trinkwasser von April bis Oktober.")
      expect(row).to have_css("button.js-dt-read-more[aria-controls='dt-place-text-#{pin.id}'][aria-expanded='false']",
                              visible: :all, text: text("list.read_more"))
    end

    it "keeps ten places open and the others behind a bar" do
      12.times { |number| place(fountain, title: "Brunnen #{number + 1}", at: (20 - number).days.ago) }

      list = phase_page.find(".dt-places-list")

      expect(list).to have_css("> ul.dt-places-list--rows > li.dt-place", count: 10)
      expect(titles(list.find("> ul.dt-places-list--rows")).first).to eq "Brunnen 12"
      expect(list).to have_css("details.js-dt-places-more > summary", text: text("list.show_more", count: 2))
      expect(list).to have_css("details.js-dt-places-more li.dt-place", count: 2, visible: :all)
      expect(list).to have_css("h3", exact_text: text("list.heading", count: 12))
    end

    it "has no bar for ten places" do
      10.times { place(fountain) }

      expect(phase_page.find(".dt-places-list")).not_to have_css("details")
    end

    it "says so when there is no place yet" do
      setting("feature.general.users_can_create_pins", "active")
      fountain

      places = phase_page.find(".dt-places")

      expect(places).to have_css(".dt-places-list .list-empty .list-empty--title", exact_text: text("list.empty"))
      expect(places).to have_css(".list-empty--text", exact_text: text("list.empty_first"))
      expect(places).to have_css(".dt-places--map .map")
    end

    it "does not invite where participants may not add places" do
      setting("feature.general.users_can_create_pins", "")

      empty = phase_page.find(".dt-places-list .list-empty")

      expect(empty).to have_css(".list-empty--title", exact_text: text("list.empty"))
      expect(empty).not_to have_css(".list-empty--text")
    end
  end

  describe "the category buttons" do
    before do
      2.times { |number| place(fountain, title: "Brunnen #{number + 1}") }
      place(shade, title: "Linde am Markt")
    end

    it "start with \"Alle\", which is pressed while nothing is picked" do
      filter = phase_page.find(".projekt-point-of-interest-toolbar .projekt-point-of-interest-filter[role='group']")
      buttons = filter.all("a[role='button']")

      expect(filter["aria-label"]).to eq text("filter.label")
      expect(buttons.map { |button| button["aria-pressed"] }).to eq %w[true false false]
      expect(buttons.first).to have_css(".projekt-point-of-interest-filter--all.-pressed", text: text("filter.all"))
      expect(buttons.first).to have_css(".projekt-point-of-interest-filter--total", exact_text: "3")
      expect(buttons[1]).to have_css(".projekt-point-of-interest-filter--chip.-active", text: "Trinkbrunnen")
      expect(buttons[1]).to have_css(".projekt-point-of-interest-filter--count", exact_text: "2")
      expect(buttons[1]).to have_css(".show-for-sr", exact_text: text("filter.unit", count: 2))
      expect(buttons[1]).not_to have_css(".-pressed")
    end

    it "filter the list like the map and tell which one is pressed" do
      page = phase_page(category_ids: [shade.id])
      buttons = page.all(".projekt-point-of-interest-filter a[role='button']")

      expect(titles(page.find(".dt-places-list"))).to eq ["Linde am Markt"]
      expect(page).to have_css("h3#dt-places-heading", exact_text: text("list.heading_filtered", shown: 1, count: 3))
      expect(buttons.map { |button| button["aria-pressed"] }).to eq %w[false false true]
      expect(buttons[2]).to have_css(".projekt-point-of-interest-filter--chip.-active.-pressed")
      expect(buttons[1]).to have_css(".projekt-point-of-interest-filter--chip.-inactive")
      expect(buttons.first).not_to have_css(".-pressed")
    end

    it "lift the choice with \"Alle\"" do
      all = phase_page(category_ids: [shade.id]).first(".projekt-point-of-interest-filter a[role='button']")

      expect(all[:href]).not_to include "category_ids"
      expect(all[:href]).to include "projekt_phase_footer_tab/#{phase.id}"
    end

    it "say so when the choice holds no place" do
      empty = category("Bank", "#8a4b08", "chair")

      list = phase_page(category_ids: [empty.id]).find(".dt-places-list")

      expect(list).to have_css(".list-empty--title", exact_text: text("list.empty"))
      expect(list).to have_css(".list-empty--text", exact_text: text("list.empty_filtered"))
    end
  end

  describe "the thumbs of a row" do
    let(:labels) { "custom.projekt_phases.point_of_interest_phases.pins.rating" }
    let(:user) { create(:user) }
    let!(:pin) { place(fountain, title: "Brunnen am Rathausplatz") }

    before { setting("feature.general.pin_ratings", "active") }

    it "are missing while places cannot be rated" do
      setting("feature.general.pin_ratings", "")

      expect(phase_page.find("li.dt-place")).not_to have_css(".dt-place--rating")
    end

    it "show the counts and the own thumb of a participant" do
      allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
      pin.rate!(user, "up")
      pin.rate!(create(:user), "down")
      sign_in user

      rating = phase_page.find("li.dt-place .dt-place--rating[role='group']")

      expect(rating["data-url"]).to eq rating_projekt_point_of_interest_pin_path(pin)
      expect(rating["data-mine"]).to eq "up"
      expect(rating["data-can-rate"]).to eq "true"
      expect(rating).to have_css("button.-up.-active[aria-pressed='true'][aria-label='#{I18n.t("#{labels}.up")}: 1']")
      expect(rating).to have_css("button.-down[aria-pressed='false'][aria-label='#{I18n.t("#{labels}.down")}: 1']")
      expect(rating).to have_css("button.-up i.fas.fa-thumbs-up")
      expect(rating).to have_css("button.-down i.far.fa-thumbs-down")
    end

    it "offer only the thumb up where the phase says so" do
      setting("feature.general.pin_ratings_up_only", "active")

      rating = phase_page.find("li.dt-place .dt-place--rating")

      expect(rating).to have_css("button.js-dt-place-vote", count: 1)
      expect(rating).to have_css("button.-up")
    end

    it "keep the reason ready for a visitor who cannot rate" do
      page = phase_page

      expect(page.find("li.dt-place .dt-place--rating")["data-can-rate"]).to eq "false"
      expect(page).to have_css(".dt-places-list template.js-dt-places-reason", visible: :all)
      expect(JSON.parse(page.find(".dt-places-list")["data-rating-labels"])).to eq(
        "up" => I18n.t("#{labels}.up"), "down" => I18n.t("#{labels}.down"), "failed" => I18n.t("#{labels}.failed")
      )
    end
  end
end
