require "rails_helper"

# The form for a place in the new design (galerie/ort-von-interesse, 09.12.2026): a sheet
# like the one of the contribution form. The category is a choice of one and is saved with
# the place; category and mark on the map are required and listed on the card "Vor dem
# Einreichen". The old design keeps the form it had.
describe "The form for a place", type: :request do
  let(:phase) { create(:point_of_interest_phase) }
  let(:user) { create(:user) }
  let(:point) do
    { type: "FeatureCollection",
      features: [{ type: "Feature", properties: {},
                   geometry: { type: "Point", coordinates: [11.589, 50.928] } }] }.to_json
  end
  let(:field) { "projekt_point_of_interest_pin[projekt_point_of_interest_category_id]" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("")
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("")
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
    # A saved map location asks a geocoder on the web for its address.
    allow(Geocoder).to receive(:search).and_return([])
    login_as(user)
  end

  def category(name, color = "#1f6feb", icon = "tint", of: phase)
    ProjektPointOfInterestCategory.create!(projekt_phase: of, name: name, color: color, icon: icon)
  end

  def text(key, **options)
    I18n.t("custom.projekt_point_of_interest_pins.new.#{key}", **options)
  end

  def checklist(key, **options)
    I18n.t("custom.user_resources.sheet.checklist.#{key}", **options)
  end

  def form
    get new_projekt_point_of_interest_pin_path(projekt_phase_id: phase.id)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  def send_place(category: nil, features: point)
    post projekt_point_of_interest_pins_path, params: {
      projekt_phase_id: phase.id,
      projekt_point_of_interest_pin: {
        projekt_point_of_interest_category_id: category&.id,
        map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15, features: features }
      }
    }
  end

  def answer
    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  describe "the sheet" do
    it "offers the categories as a choice of one, with nothing picked" do
      category("Trinkbrunnen")
      category("Schattenplatz", "#2e7d32", "tree")

      sheet = form.find("main.dt-place-form .dt-place-form--sheet")
      group = sheet.find("#dt-place-category [role='radiogroup']")

      expect(form).to have_css("h1", exact_text: text("title"))
      expect(sheet).to have_css("#dt-place-category-label", exact_text: text("category_label"))
      expect(group["aria-labelledby"]).to eq "dt-place-category-label"
      expect(group["aria-describedby"]).to eq "dt-place-category-help"
      expect(group["aria-required"]).to eq "true"
      expect(group).to have_css("input[type='radio'][name='#{field}']", count: 2, visible: :all)
      expect(group).not_to have_css("input[checked]", visible: :all)
      expect(group).to have_css("label.js-map-change-feature-style[data-feature-color='#2e7d32']" \
                                "[data-feature-icon-name='tree']", text: "Schattenplatz")
      expect(group).not_to have_css("label.marked")
    end

    it "holds the map with its hint and the field the map writes the place to" do
      sheet = form.find(".dt-place-form--sheet")

      expect(sheet).to have_css("#dt-place-map #dt-place-map-label", exact_text: text("map_label"))
      expect(sheet).to have_css("#dt-place-map-help", exact_text: text("map_help"))
      expect(sheet).to have_css("#dt-place-map #map-container .map")
      expect(sheet).to have_css("input[data-features-input-for]", visible: :all)
    end

    it "lists what is required beside it, with the button below" do
      category("Trinkbrunnen")

      side = form.find(".dt-place-form--side")

      expect(side).to have_css(".dt-checklist-title", exact_text: checklist("title"))
      expect(side).to have_css(".dt-checklist-count", exact_text: checklist("count", done: 0, total: 2))
      expect(side.all("li.dt-open a").map { |link| link[:href] }).to eq %w[#dt-place-category #dt-place-map]
      expect(side).to have_css("li[data-item='category']", text: text("checklist.category"))
      expect(side).to have_css("li[data-item='map']", text: text("checklist.map"))
      expect(side).to have_css(".dt-checklist-note[role='status']", exact_text: checklist("note_open"))
      expect(side).to have_css("input[type='submit'][value='#{I18n.t("custom.user_resources.form.submit_button")}']")
    end

    it "asks for no category where the phase has none" do
      page = form

      expect(page).not_to have_css("#dt-place-category")
      expect(page).to have_css(".dt-checklist-list li", count: 1)
      expect(page).to have_css(".dt-checklist-count", exact_text: checklist("count", done: 0, total: 1))
    end
  end

  describe "sending it" do
    let!(:fountain) { category("Trinkbrunnen") }

    it "saves the place with its category" do
      expect { send_place(category: fountain) }.to change { ProjektPointOfInterestPin.count }.by(1)

      pin = ProjektPointOfInterestPin.last
      expect(pin.projekt_point_of_interest_category).to eq fountain
      expect(pin.map_location.features["features"].size).to eq 1
      expect(response).to redirect_to(phase.url)
      expect(flash[:notice]).to eq I18n.t("custom.projekt_phases.point_of_interest_phases.pins.create.notice")
    end

    it "asks for the category and keeps the place" do
      expect { send_place }.not_to change { ProjektPointOfInterestPin.count }

      page = answer
      group = page.find("#dt-place-category.-invalid [role='radiogroup']")

      expect(group["aria-invalid"]).to eq "true"
      expect(group["aria-describedby"]).to eq "dt-place-category-help dt-place-category-error"
      expect(page).to have_css("#dt-place-category-error", text: text("errors.category"))
      expect(page).to have_css("li.dt-error[data-item='category']")
      expect(page).to have_css("li.dt-done[data-item='map']")
      expect(page).not_to have_css("#dt-place-map.-invalid")
      expect(page).to have_css(".dt-checklist.dt-has-errors .dt-checklist-note",
                               exact_text: checklist("note_errors", count: 1))
      expect(page.find("input[data-features-input-for]", visible: :all).value).to include "11.589"
    end

    it "asks for the mark on the map and keeps the category" do
      expect { send_place(category: fountain, features: "{}") }.not_to change { ProjektPointOfInterestPin.count }

      page = answer

      expect(page).to have_css("#dt-place-map.-invalid #dt-place-map-error", text: text("errors.map"))
      expect(page).to have_css("li.dt-error[data-item='map']")
      expect(page).to have_css("li.dt-done[data-item='category']")
      expect(page).to have_css("label.dt-place-tile.marked input[checked]", visible: :all)
      expect(page).not_to have_css("#dt-place-category.-invalid")
    end

    it "takes no category of another phase" do
      foreign = category("Fremd", of: create(:point_of_interest_phase))

      expect { send_place(category: foreign) }.not_to change { ProjektPointOfInterestPin.count }

      expect(answer).to have_css("#dt-place-category.-invalid #dt-place-category-error")
    end

    it "saves a place without a category where the phase has none" do
      fountain.destroy!

      expect { send_place }.to change { ProjektPointOfInterestPin.count }.by(1)
    end
  end

  describe "in the old design" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "stays the form it was" do
      category("Trinkbrunnen")

      page = form

      expect(page).to have_css("main.user-resources-form.point-of-interest-map")
      expect(page).not_to have_css(".dt-place-form")
      expect(page).not_to have_css("[role='radiogroup']")
    end

    it "saves a place as before" do
      category("Trinkbrunnen")

      expect { send_place(features: "{}") }.to change { ProjektPointOfInterestPin.count }.by(1)
    end
  end
end
