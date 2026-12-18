require "rails_helper"

describe "Adm point-of-interest pins", type: :request do
  let(:phase) { create(:point_of_interest_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:pins_path) { projekt_point_of_interest_pins_adm_projekts_phase_path(phase) }
  let(:category) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end
  let(:position) { { latitude: 50.928, longitude: 11.589, zoom: 15 } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def create_pin_record(**attributes)
    phase.projekt_point_of_interest_pins.create!(
      { author: create(:user), projekt_point_of_interest_category: category,
        map_location_attributes: position }.merge(attributes)
    )
  end

  def create_pin(**attributes)
    post adm_projekts_phase_projekt_point_of_interest_pins_path(phase), params: {
      projekt_point_of_interest_pin: {
        title: "Rats-Apotheke", address: "Markt 2, 07743 Jena", description: "Am Tresen fragen.",
        projekt_point_of_interest_category_id: category.id, map_location_attributes: position,
        image_attributes: { title: "Apotheke", user_id: actor.id,
                            attachment: fixture_file_upload("clippy.jpg", "image/jpeg") }
      }.merge(attributes)
    }
  end

  def update_pin(pin, **attributes)
    patch adm_projekts_phase_projekt_point_of_interest_pin_path(phase, pin),
          params: { projekt_point_of_interest_pin: attributes }
  end

  describe "creating a pin" do
    it "offers the form" do
      get new_adm_projekts_phase_projekt_point_of_interest_pin_path(phase)

      expect(response).to have_http_status(:ok)
    end

    it "saves all details as a staff pin of the current user" do
      expect { create_pin }.to change { phase.projekt_point_of_interest_pins.count }.by(1)

      expect(response).to redirect_to pins_path
      pin = phase.projekt_point_of_interest_pins.last
      expect(pin).to have_attributes(title: "Rats-Apotheke", address: "Markt 2, 07743 Jena",
                                     description: "Am Tresen fragen.", created_by_staff: true,
                                     author: actor, projekt_point_of_interest_category: category)
      expect(pin.map_location.latitude).to eq 50.928
      expect(pin.image.attachment).to be_attached
    end

    it "does not limit the description to the citizens' short text" do
      create_pin(description: "a" * 400)

      expect(phase.projekt_point_of_interest_pins.last.description.length).to eq 400
    end

    it "is allowed for a projekt manager with manage on the projekt" do
      login_as(manager_user(:manage))

      expect { create_pin(image_attributes: nil) }
        .to change { phase.projekt_point_of_interest_pins.count }.by(1)
    end
  end

  describe "editing a pin" do
    it "changes the details" do
      pin = create_pin_record(title: "Alt", created_by_staff: true)

      get edit_adm_projekts_phase_projekt_point_of_interest_pin_path(phase, pin)
      expect(response).to have_http_status(:ok)

      update_pin(pin, title: "Neu", address: "Löbdergraben 1", description: "Neu beschrieben")

      expect(response).to redirect_to pins_path
      expect(pin.reload)
        .to have_attributes(title: "Neu", address: "Löbdergraben 1", description: "Neu beschrieben")
    end

    it "can change and clear the short text of a citizen pin" do
      pin = create_pin_record(description: "Unpassend")

      update_pin(pin, description: "")

      expect(pin.reload.description).to be_blank
      expect(pin.created_by_staff).to be false
    end

    it "is not possible for a Masterportal pin" do
      masterportal_pin = create_pin_record(created_by_staff: true)
      masterportal_pin.update_column(:masterportal_pin_id, 4711)

      get edit_adm_projekts_phase_projekt_point_of_interest_pin_path(phase, masterportal_pin)
      expect(response).to redirect_to root_path

      update_pin(masterportal_pin, title: "Neu")
      expect(masterportal_pin.reload.title).to be_nil
    end
  end

  describe "the list" do
    let!(:staff_pin) { create_pin_record(title: "Rats-Apotheke", created_by_staff: true) }
    let!(:citizen_pin) { create_pin_record(description: "Bank im Schatten") }

    it "names title and origin of every pin and links to the form" do
      get pins_path

      expect(response.body).to include("Rats-Apotheke")
      expect(response.body).to include(new_adm_projekts_phase_projekt_point_of_interest_pin_path(phase))
      expect(response.body)
        .to include(edit_adm_projekts_phase_projekt_point_of_interest_pin_path(phase, staff_pin))
      expect(response.body).to include(I18n.t("#{list_scope}.origin.staff"))
      expect(response.body).to include(I18n.t("#{list_scope}.origin.citizen"))
    end

    it "shows only citizen pins when filtered" do
      get pins_path, params: { origin: "citizen" }

      expect(response.body).to include(dom_id_for(citizen_pin))
      expect(response.body).not_to include(dom_id_for(staff_pin))
    end

    it "shows only staff pins when filtered" do
      get pins_path, params: { origin: "staff" }

      expect(response.body).to include(dom_id_for(staff_pin))
      expect(response.body).not_to include(dom_id_for(citizen_pin))
    end

    it "exports title, address, description, category and origin in the GeoJSON download" do
      staff_pin.update!(address: "Markt 2, 07743 Jena", description: "Am Tresen fragen.")
      geometry = { "type" => "Point", "coordinates" => [11.589, 50.928] }
      point = { "type" => "Feature", "properties" => {}, "geometry" => geometry }
      [staff_pin, citizen_pin].each { |pin| pin.map_location.update!(features: point) }

      get projekt_point_of_interest_pins_adm_projekts_phase_path(phase, format: :geojson)

      properties = JSON.parse(response.body)["features"].pluck("properties")
      expect(properties.find { |p| p["id"] == staff_pin.id }).to include(
        "title" => "Rats-Apotheke", "address" => "Markt 2, 07743 Jena",
        "description" => "Am Tresen fragen.", "category" => "Wickelort", "created_by_staff" => true
      )
      expect(properties.find { |p| p["id"] == citizen_pin.id })
        .to include("description" => "Bank im Schatten", "created_by_staff" => false)
    end

    it "does not query once per pin" do
      list_queries = lambda do
        queries = []
        count_query = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
        ActiveSupport::Notifications.subscribed(count_query, "sql.active_record") { get pins_path }
        queries.size
      end

      get pins_path # The first request also signs the user in, which takes other queries.

      with_two_pins = list_queries.call
      3.times { |number| create_pin_record(title: "Ort #{number}", created_by_staff: true) }

      expect(list_queries.call).to eq with_two_pins
    end

    it "shows thumbs up and down per pin when ratings are on" do
      phase.settings.find_by!(key: "feature.general.pin_ratings").update!(value: "active")
      2.times { staff_pin.rate!(create(:user), "up") }
      staff_pin.rate!(create(:user), "down")

      get pins_path

      expect(response.body).to include(I18n.t("#{list_scope}.table.rating_up"))
      expect(response.body).to include(I18n.t("#{list_scope}.table.rating_down"))
      row = response.body[/<tr id="projekt_point_of_interest_pin_#{staff_pin.id}".*?<\/tr>/m]
      expect(row).to include(">2<").and include(">1<")
    end

    it "shows no thumbs down column when only thumbs up is offered" do
      phase.settings.find_by!(key: "feature.general.pin_ratings").update!(value: "active")
      phase.settings.find_by!(key: "feature.general.pin_ratings_up_only").update!(value: "active")

      get pins_path

      expect(response.body).to include(I18n.t("#{list_scope}.table.rating_up"))
      expect(response.body).not_to include(I18n.t("#{list_scope}.table.rating_down"))
    end

    it "shows no rating columns while ratings are off" do
      get pins_path

      expect(response.body).not_to include(I18n.t("#{list_scope}.table.rating_up"))
    end

    def list_scope
      "adm.projekts.phases.projekt_point_of_interest_pins"
    end

    def dom_id_for(pin)
      "id=\"projekt_point_of_interest_pin_#{pin.id}\""
    end
  end

  describe "settings" do
    it "offers both rating switches" do
      get general_settings_adm_projekts_phase_path(phase)

      scope = "projekt_phase_setting.point_of_interest_phase.feature.general"
      expect(response.body).to include(CGI.escapeHTML(I18n.t("#{scope}.pin_ratings")))
      expect(response.body).to include(CGI.escapeHTML(I18n.t("#{scope}.pin_ratings_up_only")))
    end
  end

  describe "a phase without points of interest" do
    it "is not found instead of failing" do
      other_phase = create(:proposal_phase, projekt: projekt)

      expect { get new_adm_projekts_phase_projekt_point_of_interest_pin_path(other_phase) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "access" do
    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { create_pin(image_attributes: nil) }.not_to change(ProjektPointOfInterestPin, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { create_pin(image_attributes: nil) }.not_to change(ProjektPointOfInterestPin, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end
