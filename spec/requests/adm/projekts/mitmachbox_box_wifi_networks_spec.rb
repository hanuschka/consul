require "rails_helper"

# Wi-Fi networks of a box's loan, managed from the box page: add, replace the
# password, delete, move up or down. The platform API is org-wide, so a network
# id from the URL is resolved against this loan's own list before anything is
# written, and the password never comes back out (page, log).
describe "Adm Mitmachbox box Wi-Fi networks", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "capabilities" => %w[schedule wifi],
      "normal_sync_seconds" => 43_200, "next_sync_by" => nil }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil }
  end
  let(:own_deployment) do
    { "id" => 9, "assignment_id" => 42, "survey_id" => 7, "survey_title" => "Marktplatz", "location" => "Rathaus",
      "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil, "windows" => [] }
  end
  let(:networks) do
    [
      { "id" => 11, "ssid" => "Rathaus-Gast", "has_password" => true, "position" => 1 },
      { "id" => 12, "ssid" => "Offen-Netz", "has_password" => false, "position" => 2 },
      { "id" => 13, "ssid" => "Foyer", "has_password" => true, "position" => 3 }
    ]
  end

  let(:assignments) { instance_double(Mitmachbox::Resources::Assignments, find: assignment) }
  let(:deployments) do
    instance_double(Mitmachbox::Resources::Deployments,
                    list: { "data" => [own_deployment], "meta" => { "total_pages" => 1 } })
  end
  let(:wifi_networks) do
    instance_double(Mitmachbox::Resources::WifiNetworks,
                    list: { "data" => networks }, create: { "id" => 14 }, update: { "id" => 11 }, delete: nil,
                    reorder: { "data" => [] })
  end
  let(:client) do
    instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments, wifi_networks: wifi_networks)
  end

  let(:box_path) { adm_projekts_phase_mitmachbox_box_path(projekt_phase, 42) }
  let(:tab_path) { mitmachbox_deployments_adm_projekts_phase_path(projekt_phase) }
  let(:new_path) { new_adm_projekts_phase_mitmachbox_box_wifi_network_path(projekt_phase, 42) }
  let(:create_path) { adm_projekts_phase_mitmachbox_box_wifi_networks_path(projekt_phase, 42) }
  let(:not_found_text) { I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de) }

  def edit_path(id = 11)
    edit_adm_projekts_phase_mitmachbox_box_wifi_network_path(projekt_phase, 42, id)
  end

  def member_path(id = 11)
    adm_projekts_phase_mitmachbox_box_wifi_network_path(projekt_phase, 42, id)
  end

  def move_up_path(id)
    move_up_adm_projekts_phase_mitmachbox_box_wifi_network_path(projekt_phase, 42, id)
  end

  def move_down_path(id)
    move_down_adm_projekts_phase_mitmachbox_box_wifi_network_path(projekt_phase, 42, id)
  end

  def t_box(key, **options)
    I18n.t("adm.projekts.mitmachbox.boxes.#{key}", locale: :de, **options)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  describe "the new form" do
    it "asks for the name and the password, with the password field never filled and hidden from password managers" do
      get new_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "WLAN hinzufügen"
      expect(body).to have_field "Name des Netzes (SSID)"
      expect(body).to have_css "input#wifi_network_ssid[maxlength='32'][autocomplete='off']"
      expect(body).to have_text "8 bis 63 Zeichen. Das Passwort wird auf der Box gespeichert und hier nie wieder angezeigt."
      expect(body).to have_field "Offenes Netz (ohne Passwort)", type: "checkbox", checked: false
      expect(body).to have_css "form[data-turbo='false'][action='#{create_path}']"
      password = body.find("input#wifi_network_password")
      expect(password[:type]).to eq "password"
      expect(password[:maxlength]).to eq "63"
      # "off" is ignored on password fields; "new-password" keeps the browser
      # from filling in the admin's own saved Consul login.
      expect(password[:autocomplete]).to eq "new-password"
      expect(password["data-1p-ignore"]).to be_present
      expect(password["data-lpignore"]).to eq "true"
      expect(password[:value]).to be_nil
    end

    it "is refused when the networks cannot be changed, with the reason" do
      own_deployment["survey_id"] = 99

      get new_path

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.other_phase")
    end
  end

  describe "create" do
    it "sends the trimmed SSID and the password, and says the box gets the network at its next sync" do
      post create_path, params: { wifi_network: { ssid: "  Gast-Netz ", password: "geheim 1234", open: "0" } }

      expect(wifi_networks).to have_received(:create).with(42, ssid: "Gast-Netz", password: "geheim 1234")
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "„Gast-Netz“ hinzugefügt. Die Box bekommt das Netz beim nächsten Abgleich."
    end

    it "sends a nil password for an open network, ignoring a typed one" do
      post create_path, params: { wifi_network: { ssid: "Cafe", password: "vergessen-zu-leeren", open: "1" } }

      expect(wifi_networks).to have_received(:create).with(42, ssid: "Cafe", password: nil)
      expect(flash[:notice]).to start_with "„Cafe“ hinzugefügt."
    end

    it "re-renders an empty form with both texts, and writes nothing" do
      post create_path, params: { wifi_network: { ssid: "", password: "", open: "0" } }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_text "Bitte geben Sie den Namen des Netzes ein."
      expect(body).to have_text "Bitte geben Sie ein Passwort ein oder wählen Sie „Offenes Netz (ohne Passwort)“."
      expect(wifi_networks).not_to have_received(:create)
    end

    it "keeps the SSID and the open flag of an incomplete form" do
      post create_path, params: { wifi_network: { ssid: "Foyer-2", password: "", open: "0" } }

      body = Capybara.string(response.body)
      expect(body).to have_field "Name des Netzes (SSID)", with: "Foyer-2"
      expect(body).to have_field "Offenes Netz (ohne Passwort)", checked: false
    end

    context "when the platform rejects the password" do
      let(:typed) { "zu-kurz-pw" }
      let(:error) do
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "invalid_password",
                                        api_message: "Das Passwort muss 8 bis 63 Zeichen lang sein.")
      end

      before { allow(wifi_networks).to receive(:create).and_raise(error) }

      it "re-renders the form with 422, the SSID kept and the password field empty" do
        post create_path, params: { wifi_network: { ssid: "Gast-Netz", password: typed, open: "0" } }

        expect(response).to have_http_status(:unprocessable_entity)
        body = Capybara.string(response.body)
        expect(body).to have_text "Das Passwort muss 8 bis 63 Zeichen lang sein."
        expect(body).to have_field "Name des Netzes (SSID)", with: "Gast-Netz"
        expect(body.find("input#wifi_network_password")[:value]).to be_nil
        expect(body).to have_css "form[data-turbo='false']"
        expect(flash[:notice]).to be_blank
      end

      it "never puts the typed password anywhere in the response" do
        post create_path, params: { wifi_network: { ssid: "Gast-Netz", password: typed, open: "0" } }

        expect(response.body).not_to include(typed)
      end
    end

    it "returns to the box page with the error for any other platform error" do
      allow(wifi_networks).to receive(:create).and_raise(Mitmachbox::ConnectionError.new)

      post create_path, params: { wifi_network: { ssid: "Gast", password: "geheim123", open: "0" } }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
    end

    it "needs the wifi_network params" do
      expect { post create_path, params: {} }.to raise_error(ActionController::ParameterMissing)

      expect(wifi_networks).not_to have_received(:create)
    end
  end

  describe "the password form" do
    it "asks for a new password for the network, without showing the old one" do
      get edit_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "Passwort für „Rathaus-Gast“"
      expect(body).to have_field "Neues Passwort", type: "password"
      expect(body).to have_field "Offenes Netz (ohne Passwort)", type: "checkbox"
      expect(body).not_to have_field "Name des Netzes (SSID)"
      expect(body).to have_css "form[data-turbo='false'][action='#{member_path}']"
      password = body.find("input#wifi_network_password")
      expect(password[:autocomplete]).to eq "new-password"
      expect(password["data-1p-ignore"]).to be_present
      expect(password[:value]).to be_nil
    end

    it "refuses a network id of another loan" do
      get edit_path(99)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
    end
  end

  describe "update" do
    it "sends only the password and says the password was replaced" do
      patch member_path, params: { wifi_network: { password: "neues-passwort", open: "0" } }

      expect(wifi_networks).to have_received(:update).with(42, 11, password: "neues-passwort")
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "Passwort für „Rathaus-Gast“ ersetzt."
    end

    it "sends nil for an open network and says so" do
      patch member_path, params: { wifi_network: { password: "", open: "1" } }

      expect(wifi_networks).to have_received(:update).with(42, 11, password: nil)
      expect(flash[:notice]).to eq "„Rathaus-Gast“ ist jetzt ein offenes Netz."
    end

    it "passes the platform's own id on, not the raw param string" do
      patch member_path("11"), params: { wifi_network: { password: "neues-passwort", open: "0" } }

      expect(wifi_networks).to have_received(:update).with(42, 11, password: "neues-passwort")
    end

    it "re-renders an empty form without writing" do
      patch member_path, params: { wifi_network: { password: "", open: "0" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text "Bitte geben Sie ein Passwort ein oder wählen Sie „Offenes Netz (ohne Passwort)“."
      expect(wifi_networks).not_to have_received(:update)
    end

    it "re-renders the platform's rejection with 422, the password field empty and the typed one not in the page" do
      error = Mitmachbox::ValidationError.new(http_status: 422, api_code: "invalid_password",
                                              api_message: "Das Passwort muss 8 bis 63 Zeichen lang sein.")
      allow(wifi_networks).to receive(:update).and_raise(error)

      patch member_path, params: { wifi_network: { password: "kurz-pw", open: "0" } }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "Passwort für „Rathaus-Gast“"
      expect(body).to have_text "Das Passwort muss 8 bis 63 Zeichen lang sein."
      expect(body.find("input#wifi_network_password")[:value]).to be_nil
      expect(response.body).not_to include("kurz-pw")
    end

    it "refuses a network id of another loan and writes nothing" do
      patch member_path(99), params: { wifi_network: { password: "neues-passwort", open: "0" } }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(wifi_networks).not_to have_received(:update)
    end
  end

  describe "destroy" do
    it "deletes the network and names it in the flash" do
      delete member_path(13)

      expect(wifi_networks).to have_received(:delete).with(42, 13)
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "„Foyer“ gelöscht."
    end

    it "refuses a network id of another loan and writes nothing" do
      delete member_path(99)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(wifi_networks).not_to have_received(:delete)
    end

    it "shows a platform refusal on the box page" do
      allow(wifi_networks).to receive(:delete).and_raise(Mitmachbox::ConnectionError.new)

      delete member_path(13)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
    end
  end

  describe "moving" do
    it "moves the second of three up by sending the whole new order" do
      patch move_up_path(12)

      expect(wifi_networks).to have_received(:reorder).with(42, [12, 11, 13])
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "Reihenfolge gespeichert."
    end

    it "moves the second of three down" do
      patch move_down_path(12)

      expect(wifi_networks).to have_received(:reorder).with(42, [11, 13, 12])
      expect(flash[:notice]).to eq "Reihenfolge gespeichert."
    end

    it "orders by the platform's positions, not by the list order" do
      networks.reverse!

      patch move_up_path(13)

      expect(wifi_networks).to have_received(:reorder).with(42, [11, 13, 12])
    end

    it "does nothing for the first network moved up" do
      patch move_up_path(11)

      expect(response).to redirect_to(box_path)
      expect(wifi_networks).not_to have_received(:reorder)
      expect(flash[:notice]).to be_blank
    end

    it "does nothing for the last network moved down" do
      patch move_down_path(13)

      expect(response).to redirect_to(box_path)
      expect(wifi_networks).not_to have_received(:reorder)
    end

    it "refuses a network id of another loan and writes nothing" do
      patch move_up_path(99)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(wifi_networks).not_to have_received(:reorder)
    end
  end

  describe "when the networks cannot be changed" do
    def expect_every_write_refused(reason)
      get new_path
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      post create_path, params: { wifi_network: { ssid: "Gast", password: "geheim123", open: "0" } }
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      get edit_path
      expect(response).to redirect_to(box_path)

      patch member_path, params: { wifi_network: { password: "neues-passwort", open: "0" } }
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      delete member_path
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      patch move_up_path(12)
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      patch move_down_path(12)
      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq t_box("wifi.#{reason}")

      expect(wifi_networks).not_to have_received(:create)
      expect(wifi_networks).not_to have_received(:update)
      expect(wifi_networks).not_to have_received(:delete)
      expect(wifi_networks).not_to have_received(:reorder)
    end

    it "refuses every write with the phase hint when this survey is not on the box" do
      own_deployment["survey_id"] = 99

      expect_every_write_refused("other_phase")
    end

    it "refuses every write with the firmware hint without the wifi capability" do
      device["capabilities"] = %w[schedule]

      expect_every_write_refused("needs_firmware")
    end

    it "refuses every write with the loan hint when the loan is not active" do
      assignment["status"] = "scheduled"

      expect_every_write_refused("not_active")
    end

    it "redirects to the tab for an ended loan, like the other box pages" do
      assignment["status"] = "ended"

      post create_path, params: { wifi_network: { ssid: "Gast", password: "geheim123", open: "0" } }

      expect(response).to redirect_to(tab_path)
      expect(wifi_networks).not_to have_received(:create)
    end
  end

  describe "the buttons on the box page" do
    def page
      get box_path
      Capybara.string(response.body)
    end

    it "offers add, and per row the moves, the password and delete in a table" do
      body = page

      expect(body).to have_css "a[href='#{new_path}']", text: "WLAN hinzufügen"
      rows = body.all("table.mmb-wifi-table tbody tr").to_a
      expect(rows.size).to eq 3
      expect(rows[0]).to have_css "a[href='#{move_down_path(11)}'][data-turbo-method='patch']"
      expect(rows[1]).to have_css "a[href='#{move_up_path(12)}'][data-turbo-method='patch']"
      expect(rows[2]).to have_css "a[href='#{move_up_path(13)}']"
      expect(rows[0]).to have_css "a[href='#{edit_path(11)}']", text: "Passwort ersetzen"
      expect(rows[1]).to have_css "a[href='#{edit_path(12)}']", text: "Passwort setzen"
      expect(rows[2]).to have_css "a[href='#{member_path(13)}'][data-turbo-method='delete']" \
                                  "[data-turbo-confirm='Die Box vergisst „Foyer“ beim nächsten Abgleich.']"
    end

    it "names the network in each row button's accessible name; moves and delete are icons with that name" do
      body = page

      expect(body).to have_css "a.round-icon-button[href='#{move_down_path(11)}']" \
                               "[aria-label='Nach unten: Rathaus-Gast'][title='Nach unten: Rathaus-Gast']"
      expect(body).to have_css "a.round-icon-button[href='#{move_up_path(12)}'][aria-label='Nach oben: Offen-Netz']"
      expect(body).to have_css "a[href='#{edit_path(11)}'][aria-label='Passwort ersetzen: Rathaus-Gast']",
                               text: "Passwort ersetzen"
      expect(body).to have_css "a[href='#{edit_path(12)}'][aria-label='Passwort setzen: Offen-Netz']",
                               text: "Passwort setzen"
      expect(body).to have_css "a.round-icon-button[href='#{member_path(13)}'][aria-label='Löschen: Foyer']"
    end

    it "escapes a network name with HTML" do
      networks.first["ssid"] = "<b>Gast</b><script>alert(1)</script>"

      get box_path

      expect(response.body).not_to include "<b>Gast</b>"
      expect(response.body).not_to include "<script>alert(1)</script>"
      expect(response.body).to include "&lt;b&gt;Gast&lt;/b&gt;"
    end

    it "has no move up on the first row and no move down on the last" do
      body = page

      expect(body).not_to have_css "a[href='#{move_up_path(11)}']"
      expect(body).not_to have_css "a[href='#{move_down_path(13)}']"
    end

    it "offers add and delete for a single network, but no moves" do
      networks.slice!(1..)

      body = page

      expect(body).to have_css "a[href='#{new_path}']"
      expect(body).to have_css "a[href='#{member_path(11)}'][data-turbo-method='delete']"
      expect(body).not_to have_css "a[aria-label^='Nach oben']"
      expect(body).not_to have_css "a[aria-label^='Nach unten']"
    end

    it "offers add below five networks, and hides it at five" do
      networks << { "id" => 14, "ssid" => "Vier", "has_password" => true, "position" => 4 }
      expect(page).to have_css "a[href='#{new_path}']"

      networks << { "id" => 15, "ssid" => "Fuenf", "has_password" => true, "position" => 5 }
      body = page

      expect(body).not_to have_css "a", text: "WLAN hinzufügen"
      expect(body).to have_css "a[href='#{edit_path(15)}']"
    end

    it "offers add on an empty list" do
      networks.clear

      expect(page).to have_css "a[href='#{new_path}']", text: "WLAN hinzufügen"
    end

    it "shows no buttons at all when the networks cannot be changed" do
      own_deployment["survey_id"] = 99

      body = page

      expect(body).to have_text "Rathaus-Gast"
      expect(body).not_to have_css "a", text: "WLAN hinzufügen"
      %w[Nach\ oben Nach\ unten Passwort\ ersetzen Passwort\ setzen Löschen].each do |text|
        expect(body).not_to have_css "a", text: text
      end
    end
  end

  describe "without the right to update the phase" do
    let(:user) { create(:user) }

    before { login_as(user) }

    it "refuses the way the other phase actions do, writing nothing" do
      post create_path, params: { wifi_network: { ssid: "Gast", password: "geheim123", open: "0" } }

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
      expect(wifi_networks).not_to have_received(:create)
      expect(assignments).not_to have_received(:find)
    end
  end

  describe "the password in the log" do
    it "is filtered from the request parameters, nested like the form sends it" do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

      filtered = filter.filter("wifi_network" => { "ssid" => "Gast", "password" => "geheim123", "open" => "0" })

      expect(filtered["wifi_network"]["password"]).to eq "[FILTERED]"
      expect(filtered["wifi_network"]["ssid"]).to eq "Gast"
    end
  end
end
