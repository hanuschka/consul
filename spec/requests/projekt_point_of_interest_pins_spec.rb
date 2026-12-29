require "rails_helper"

describe "Point-of-interest pins", type: :request do
  let(:phase) { create(:point_of_interest_phase) }
  let(:user) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("")
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("")
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
    login_as(user)
  end

  def short_text(value)
    phase.settings.find_by!(key: "feature.general.users_can_add_pin_short_text").update!(value: value)
  end

  let(:point) do
    { type: "FeatureCollection",
      features: [{ type: "Feature", properties: {},
                   geometry: { type: "Point", coordinates: [11.589, 50.928] } }] }.to_json
  end

  def create_pin(description)
    post projekt_point_of_interest_pins_path, params: {
      projekt_phase_id: phase.id,
      projekt_point_of_interest_pin: {
        description: description,
        map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15, features: point }
      }
    }
  end

  context "when citizens may add a short text" do
    before { short_text("active") }

    it "saves the short text with the pin" do
      expect { create_pin("Bank im Schatten") }.to change { ProjektPointOfInterestPin.count }.by(1)

      pin = ProjektPointOfInterestPin.last
      expect(pin.description).to eq "Bank im Schatten"
      expect(pin.created_by_staff).to be false
    end

    it "shows the form again when the text is too long" do
      expect { create_pin("a" * 151) }.not_to change { ProjektPointOfInterestPin.count }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("js-pin-short-text")
    end

    it "offers the short text field in the form" do
      get new_projekt_point_of_interest_pin_path(projekt_phase_id: phase.id)

      expect(response.body).to include('maxlength="150"')
      expect(response.body).to include("0 / 150")
    end
  end

  context "when citizens may not add a short text" do
    it "drops a short text sent anyway" do
      expect { create_pin("Bank im Schatten") }.to change { ProjektPointOfInterestPin.count }.by(1)

      expect(ProjektPointOfInterestPin.last.description).to be_blank
    end

    it "does not offer the short text field" do
      get new_projekt_point_of_interest_pin_path(projekt_phase_id: phase.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("js-pin-short-text")
    end
  end
end
