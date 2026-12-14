require "rails_helper"

describe "Focus of the address search on a map", type: :system do
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end

  before do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
    login_as(create(:user))
  end

  it "draws the focus ring around the whole search box, not the inner field" do
    visit new_projekt_point_of_interest_pin_path(origin: "projekt", projekt_id: projekt.id,
                                                 projekt_phase_id: phase.id)

    # On a map narrower than 700 pixels the search is folded into the knob "Adresse suchen"
    # of the tool column (maps/leaflet.js toggleControlVisibility); open it like a visitor.
    find(".js-map-search-toggle").click if page.has_css?(".js-map-search-toggle", wait: 2)

    find(".leaflet-control-geosearch input[type='text']", visible: true).click

    styles = page.evaluate_script(<<~JS)
      (function() {
        var input = document.activeElement;
        var form = input.closest("form");
        return [getComputedStyle(input).outlineStyle, getComputedStyle(form).outlineStyle];
      })()
    JS

    expect(styles).to eq %w[none solid]
  end
end
