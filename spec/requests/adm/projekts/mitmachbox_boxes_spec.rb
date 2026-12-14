require "rails_helper"

# The box page inside the Mitmachbox phase: facts, firmware, schedule and Wi-Fi
# of one box (loan), read-only. The platform API is org-wide, so the page lists
# every servable deployment of the box and treats only this phase's survey as
# its own.
describe "Adm Mitmachbox box page", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "last_synced_at" => "2026-11-26T09:30:00Z",
      "battery_percent" => 78.0, "firmware_version" => "2.1.0", "capabilities" => %w[schedule wifi],
      "firmware_update" => { "state" => "idle", "target_version" => "2.2.0" },
      "normal_sync_seconds" => 43_200, "next_sync_by" => "2026-11-27T21:30:00Z" }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "battery_days" => 34,
      "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => "2026-12-31T00:00:00Z" }
  end
  let(:window) do
    { "id" => 1, "kind" => "weekly", "weekdays" => [1, 2, 3, 4, 5], "date" => nil, "starts_at_minute" => 540,
      "ends_at_minute" => 720, "interval" => "haeufig", "label" => "Mo–Fr 9:00–12:00" }
  end
  let(:own_deployment) do
    { "id" => 9, "assignment_id" => 42, "survey_id" => 7, "survey_title" => "Marktplatz", "location" => "Rathaus",
      "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil, "windows" => [window] }
  end
  let(:deployments_list) { [own_deployment] }
  let(:networks) { [{ "id" => 1, "ssid" => "Rathaus-Gast", "has_password" => true, "position" => 1 }] }

  let(:assignments) { instance_double(Mitmachbox::Resources::Assignments, find: assignment) }
  let(:deployments) do
    instance_double(Mitmachbox::Resources::Deployments,
                    list: { "data" => deployments_list, "meta" => { "total_pages" => 1 } })
  end
  let(:wifi_networks) { instance_double(Mitmachbox::Resources::WifiNetworks, list: { "data" => networks }) }
  let(:client) do
    instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments, wifi_networks: wifi_networks)
  end

  let(:tab_path) { mitmachbox_deployments_adm_projekts_phase_path(projekt_phase) }
  let(:box_path) { adm_projekts_phase_mitmachbox_box_path(projekt_phase, 42) }
  let(:connection_text) { I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de) }
  let(:not_found_text) { I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def page
    get box_path
    Capybara.string(response.body)
  end

  def t_box(key, **options)
    I18n.t("adm.projekts.mitmachbox.boxes.#{key}", locale: :de, **options)
  end

  describe "facts and firmware" do
    it "shows the serial, location, loan, last sync, battery with forecast and the firmware line" do
      get box_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_text "MMB-V2-0007"
      expect(body).to have_text t_box("facts.location")
      expect(body).to have_text "Rathaus"
      expect(body).to have_text "seit 01.11.2026 bis 31.12.2026"
      expect(body).to have_text "78 %"
      expect(body).to have_text "reicht ca. 34 Tage"
      expect(client.assignments).to have_received(:find).with("42")
    end

    it "lists the firmware among the facts" do
      item = page.find(".kern-description-list-item", text: t_box("facts.firmware"))

      expect(item.find("dd")).to have_text "2.1.0 · Update wartet"
    end

    it "says there is no location and no sync yet when the box has none" do
      device.merge!("last_synced_at" => nil, "battery_percent" => nil)
      own_deployment["location"] = nil
      assignment.delete("battery_days")

      body = page

      expect(body).to have_text t_box("facts.no_location")
      expect(body).to have_text t_box("facts.never_synced")
      expect(body).not_to have_text "reicht ca."
    end
  end

  describe "schedule" do
    it "lists the deployment with survey, location and period and its windows with their tags" do
      body = page

      expect(body).to have_text t_box("schedule.title")
      expect(body).to have_text "Marktplatz · Rathaus · seit 01.11.2026"
      expect(body).to have_text "Mo–Fr 9:00–12:00 · häufig"
      expect(body).to have_css ".kern-badge.kern-badge--info", text: /≈ [\d,]+ MB\/Monat/
    end

    it "tags a running window as running and still shows its volume" do
      travel_to Time.find_zone("Europe/Berlin").local(2026, 11, 27, 10, 0) do
        body = page

        expect(body).to have_text t_box("window.running")
        expect(body).to have_text(/≈ [\d,]+ MB\/Monat/)
      end
    end

    it "tags a window that is not running now with its volume only" do
      travel_to Time.find_zone("Europe/Berlin").local(2026, 11, 27, 15, 0) do
        body = page

        expect(body).not_to have_text t_box("window.running")
        expect(body).to have_text(/≈ [\d,]+ MB\/Monat/)
      end
    end

    it "tags a one-off window whose day is over as past" do
      own_deployment["windows"] = [window.merge("kind" => "once", "date" => "2026-11-20", "weekdays" => [],
                                                "label" => "20.11.2026 9:00–12:00")]

      body = page

      expect(body).to have_text "20.11.2026 9:00–12:00 · häufig"
      expect(body).to have_text t_box("window.past")
      expect(body).not_to have_text "MB/Monat"
    end

    it "says a deployment without windows runs all day" do
      own_deployment["windows"] = []

      expect(page).to have_text t_box("schedule.all_day")
    end

    it "tags a scheduled deployment as planned and from the start date" do
      own_deployment.merge!("status" => "scheduled", "starts_at" => 1.month.from_now.iso8601)

      body = page

      expect(body).to have_text t_box("schedule.planned")
      expect(body).to have_text "ab "
    end

    it "marks the deployment of another survey and offers no change for it" do
      deployments_list << { "id" => 10, "assignment_id" => 42, "survey_id" => 99, "survey_title" => "Fremdumfrage",
                            "location" => nil, "status" => "scheduled", "starts_at" => 1.month.from_now.iso8601,
                            "ends_at" => nil, "windows" => [] }

      body = page

      expect(body).to have_text "Fremdumfrage · #{t_box('facts.no_location')}"
      expect(body).to have_css ".kern-badge.kern-badge--info", text: t_box("schedule.other_survey")
    end

    it "leaves out deployments that have ended" do
      deployments_list.unshift({ "id" => 11, "assignment_id" => 42, "survey_id" => 7, "survey_title" => "Altumfrage",
                                 "location" => nil, "status" => "ended", "starts_at" => "2026-01-01T00:00:00Z",
                                 "ends_at" => "2026-02-01T00:00:00Z", "windows" => [] })

      body = page

      expect(body).not_to have_text "Altumfrage"
      expect(body).to have_text "Marktplatz"
    end

    it "puts the running deployment before a planned one" do
      deployments_list.unshift({ "id" => 12, "assignment_id" => 42, "survey_id" => 99, "survey_title" => "Spaeter",
                                 "location" => nil, "status" => "scheduled", "starts_at" => 1.month.from_now.iso8601,
                                 "ends_at" => nil, "windows" => [] })

      expect(page.text).to match(/Marktplatz.*Spaeter/m)
    end

    it "says the box shows no survey when it has no deployment" do
      deployments_list.clear

      expect(page).to have_text t_box("schedule.no_deployment")
    end

    it "shows the plan footer with the baseline" do
      body = page

      expect(body).to have_text(/Über Mobilfunk braucht dieser Zeitplan etwa [\d,]+ MB im Monat/)
      expect(body).to have_text(/Davon etwa [\d,]+ MB für Abgleiche außerhalb der Zeitfenster/)
      expect(body).not_to have_text "KB je Abgleich"
      expect(body).not_to have_text "mehr als das Budget von 4 MB"
    end

    it "shows no plan footer for a box whose deployments all run all day, like the platform" do
      own_deployment["windows"] = []

      body = page

      expect(body).not_to have_text "Über Mobilfunk braucht dieser Zeitplan"
      expect(body).not_to have_text "für Abgleiche außerhalb der Zeitfenster"
    end

    it "shows no plan footer when every window is over" do
      own_deployment["windows"] = [window.merge("kind" => "once", "date" => "2026-11-20", "weekdays" => [])]

      travel_to Time.find_zone("Europe/Berlin").local(2026, 11, 27, 10, 0) do
        body = page

        expect(body).not_to have_text "Über Mobilfunk braucht dieser Zeitplan"
        expect(body).not_to have_text "für Abgleiche außerhalb der Zeitfenster"
      end
    end

    it "copes with dates and weekdays the platform did not send" do
      device["last_synced_at"] = "gestern"
      own_deployment["starts_at"] = nil
      own_deployment["windows"] = [window.merge("weekdays" => nil)]
      device["capabilities"] = nil

      get box_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_text t_box("facts.never_synced")
      expect(body).to have_text "Marktplatz · Rathaus · –"
      expect(body).to have_text "Mo–Fr 9:00–12:00"
      expect(body).to have_text t_box("schedule.needs_firmware")
    end

    it "warns when the plan exceeds the budget" do
      own_deployment["windows"] = [window.merge("interval" => "live", "starts_at_minute" => 0,
                                                "ends_at_minute" => 1440, "weekdays" => [1, 2, 3, 4, 5, 6, 7])]

      expect(page).to have_text "mehr als das Budget von 4 MB"
    end

    it "is read-only with a copy line when the box lacks the schedule capability" do
      device["capabilities"] = %w[wifi]

      body = page

      expect(body).to have_text t_box("schedule.needs_firmware")
      expect(body).to have_text "Mo–Fr 9:00–12:00"
    end

    describe "window buttons" do
      let(:foreign_window) do
        window.merge("id" => 2, "weekdays" => [6, 7], "label" => "Sa–So 9:00–12:00")
      end
      let(:foreign_deployment) do
        { "id" => 10, "assignment_id" => 42, "survey_id" => 99, "survey_title" => "Fremdumfrage", "location" => nil,
          "status" => "scheduled", "starts_at" => 1.month.from_now.iso8601, "ends_at" => nil,
          "windows" => [foreign_window] }
      end
      let(:new_window_path) { new_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42) }
      let(:edit_window_path) do
        edit_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, 1, deployment_id: 9)
      end
      let(:delete_window_path) do
        adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, 1, deployment_id: 9)
      end

      it "offers adding a window, and changing and deleting the windows of the own deployment" do
        body = page

        expect(body).to have_css "a[href='#{new_window_path}']", text: t_box("schedule.add_window")
        expect(body).to have_link t_box("schedule.change_window"), href: edit_window_path
        expect(body).to have_link t_box("schedule.delete_window"), href: delete_window_path
        expect(body).to have_css "a[href='#{delete_window_path}'][data-turbo-method='delete']"
      end

      it "names the window in the buttons' accessible names, without changing the visible text" do
        body = page

        expect(body).to have_css "a[href='#{edit_window_path}'][aria-label='Ändern: Mo–Fr 9:00–12:00']",
                                 text: t_box("schedule.change_window")
        expect(body).to have_css "a[href='#{delete_window_path}'][aria-label='Löschen: Mo–Fr 9:00–12:00']",
                                 text: t_box("schedule.delete_window")
      end

      it "confirms the deletion with the window's label, and adds the all-day sentence for the last window" do
        body = page

        expect(body).to have_css "a[href='#{delete_window_path}'][data-turbo-confirm='Zeitfenster Mo–Fr 9:00–12:00 " \
                                 "löschen? Ohne Zeitfenster läuft der Einsatz wieder ganztags.']"
      end

      it "leaves out the all-day sentence when other windows remain" do
        own_deployment["windows"] = [window, window.merge("id" => 3, "weekdays" => [6], "label" => "Sa 9:00–12:00")]

        body = page

        expect(body).to have_css "a[data-turbo-confirm='Zeitfenster Mo–Fr 9:00–12:00 löschen?']"
        expect(body).not_to have_css "a[data-turbo-confirm*='ganztags']"
      end

      it "offers adding a window to each own deployment, named by its survey and location" do
        deployments_list << foreign_deployment
        deployment_window_path = new_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, deployment_id: 9)

        body = page

        expect(body).to have_css "a[href='#{deployment_window_path}'][aria-label='Zeitfenster für diesen Einsatz: Marktplatz · Rathaus']",
                                 text: "Zeitfenster für diesen Einsatz"
        expect(body).to have_css "a[href*='deployment_id=']", text: "Zeitfenster für diesen Einsatz", count: 1
        expect(body).not_to have_css "a[href*='deployment_id=10']"
      end

      it "leaves out the per-deployment link without the schedule capability" do
        device["capabilities"] = %w[wifi]

        expect(page).not_to have_css "a", text: "Zeitfenster für diesen Einsatz"
      end

      it "gives the windows of another survey's deployment no buttons" do
        deployments_list << foreign_deployment

        body = page

        expect(body).to have_text "Sa–So 9:00–12:00"
        expect(body).to have_link t_box("schedule.change_window"), count: 1
        # "Löschen" is also the Wi-Fi button's text: count the window links by their route.
        expect(body).to have_css "a[href*='/windows/'][data-turbo-method='delete']", text: t_box("schedule.delete_window"), count: 1
        expect(body).not_to have_css "a[href*='/windows/2']"
      end

      it "offers adding a window to a box that shows only another survey's deployment" do
        deployments_list.replace([foreign_deployment])

        body = page

        expect(body).to have_css "a[href='#{new_window_path}']", text: t_box("schedule.add_window")
        expect(body).not_to have_link t_box("schedule.change_window")
        expect(body).not_to have_link t_box("schedule.delete_window")
      end

      it "offers nothing without the schedule capability" do
        device["capabilities"] = %w[wifi]

        body = page

        expect(body).to have_text "Mo–Fr 9:00–12:00"
        expect(body).not_to have_css "a", text: t_box("schedule.add_window")
        expect(body).not_to have_link t_box("schedule.change_window")
        expect(body).not_to have_css "a[href*='/windows/']"
      end
    end
  end

  describe "Wi-Fi" do
    it "lists the networks with their password state" do
      networks << { "id" => 2, "ssid" => "Offen-Netz", "has_password" => false, "position" => 2 }

      body = page

      expect(body).to have_text t_box("wifi.title")
      rows = body.all("table.mmb-wifi-table tbody tr").to_a
      expect(rows.map { |row| row.find("th").text }).to eq(%w[Rathaus-Gast Offen-Netz])
      expect(rows.first).to have_css ".kern-badge.kern-badge--success", text: t_box("wifi.has_password")
      expect(rows.last).to have_css ".kern-badge.kern-badge--warning", text: t_box("wifi.open_network")
      expect(client.wifi_networks).to have_received(:list).with(42)
    end

    it "says there are no networks and shows no gate hint when the gates are open" do
      networks.clear

      body = page

      expect(body).to have_text t_box("wifi.empty")
      expect(body).not_to have_text t_box("wifi.needs_firmware")
      expect(body).not_to have_text t_box("wifi.not_active")
      expect(body).not_to have_text t_box("wifi.other_phase")
    end

    it "says the box needs newer firmware without the wifi capability" do
      device["capabilities"] = %w[schedule]

      expect(page).to have_text t_box("wifi.needs_firmware")
    end

    it "says the loan is not active when it has not started" do
      assignment["status"] = "scheduled"

      body = page

      expect(body).to have_text t_box("wifi.not_active")
      expect(body).not_to have_text t_box("wifi.needs_firmware")
    end

    it "points to the phase of the survey the box shows when this phase's survey is not on it" do
      own_deployment["survey_id"] = 99

      expect(page).to have_text t_box("wifi.other_phase")
    end

    it "treats a deployment of this survey that has ended as not showing it" do
      own_deployment["status"] = "ended"

      expect(page).to have_text t_box("wifi.other_phase")
    end
  end

  describe "a legacy box" do
    before do
      device["capabilities"] = []
      device["firmware_version"] = nil
      own_deployment["windows"] = []
      networks.clear
    end

    it "shows only the legacy line instead of both sections" do
      body = page

      expect(body).to have_text t_box("legacy")
      expect(body).to have_text t_box("firmware.unknown")
      expect(body).not_to have_css "h2", text: t_box("schedule.title")
      expect(body).not_to have_css "h2", text: t_box("wifi.title")
    end

    it "shows both sections when windows exist, the Wi-Fi one read-only with its firmware hint" do
      own_deployment["windows"] = [window]

      body = page

      expect(body).not_to have_text t_box("legacy")
      expect(body).to have_css "h2", text: t_box("schedule.title")
      expect(body).to have_css "h2", text: t_box("wifi.title")
      expect(body).to have_text t_box("wifi.needs_firmware")
    end

    it "shows both sections when networks exist, the schedule one read-only with its firmware hint" do
      networks << { "id" => 1, "ssid" => "Rathaus-Gast", "has_password" => true, "position" => 1 }

      body = page

      expect(body).not_to have_text t_box("legacy")
      expect(body).to have_css "h2", text: t_box("wifi.title")
      expect(body).to have_css "h2", text: t_box("schedule.title")
      expect(body).to have_text t_box("wifi.needs_firmware")
      expect(body).to have_text t_box("schedule.needs_firmware")
      expect(body).not_to have_css "a", text: t_box("schedule.add_window")
    end
  end

  describe "a box with only one capability" do
    it "shows the schedule firmware hint on a Wi-Fi-only box without windows, and the Wi-Fi section" do
      device["capabilities"] = %w[wifi]
      own_deployment["windows"] = []

      body = page

      expect(body).not_to have_text t_box("legacy")
      expect(body).to have_css "h2", text: t_box("schedule.title")
      expect(body).to have_text t_box("schedule.needs_firmware")
      expect(body).to have_css "h2", text: t_box("wifi.title")
      expect(body).to have_text "Rathaus-Gast"
    end

    it "shows the Wi-Fi firmware hint on a schedule-only box without networks, and the schedule section" do
      device["capabilities"] = %w[schedule]
      networks.clear

      body = page

      expect(body).not_to have_text t_box("legacy")
      expect(body).to have_css "h2", text: t_box("wifi.title")
      expect(body).to have_text t_box("wifi.needs_firmware")
      expect(body).to have_text t_box("wifi.empty")
      expect(body).to have_css "h2", text: t_box("schedule.title")
      expect(body).to have_css "a", text: t_box("schedule.add_window")
    end
  end

  describe "editability predicates (used by the schedule and Wi-Fi forms)" do
    let(:controller_instance) { Adm::Projekts::MitmachboxBoxesController.new }

    def editable(assignment_hash, deployments_array)
      controller_instance.instance_variable_set(:@assignment, assignment_hash)
      controller_instance.instance_variable_set(:@own_deployments, deployments_array)
      [controller_instance.send(:schedule_editable?), controller_instance.send(:wifi_editable?)]
    end

    it "allows the schedule with the capability while the loan has not ended" do
      expect(editable(assignment, [own_deployment]).first).to be true
      expect(editable(assignment.merge("status" => "scheduled"), []).first).to be true
      expect(editable(assignment.merge("status" => "ended"), []).first).to be false
      expect(editable(assignment.merge("device" => device.merge("capabilities" => %w[wifi])), []).first).to be false
    end

    it "allows Wi-Fi only with the capability, an active loan and a deployment of this survey on the box" do
      expect(editable(assignment, [own_deployment]).last).to be true
      expect(editable(assignment, []).last).to be false
      expect(editable(assignment.merge("status" => "scheduled"), [own_deployment]).last).to be false
      expect(editable(assignment.merge("device" => device.merge("capabilities" => %w[schedule])),
                      [own_deployment]).last).to be false
    end
  end

  describe "a box the tab would not list" do
    it "redirects to the tab with the not-found alert when the platform does not know the box" do
      allow(assignments).to receive(:find).and_raise(Mitmachbox::NotFoundError.new(api_code: "not_found", http_status: 404))

      get box_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq not_found_text
    end

    it "redirects to the tab with the not-found alert for an ended loan" do
      assignment["status"] = "ended"

      get box_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq not_found_text
    end
  end

  describe "when the platform is down" do
    it "renders the error inline with status 200 and no redirect" do
      allow(assignments).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      get box_path

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_text connection_text
    end

    it "renders an error from the Wi-Fi call inline too" do
      allow(wifi_networks).to receive(:list).and_raise(Mitmachbox::ConnectionError.new)

      get box_path

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_text connection_text
    end
  end

  describe "without the right to update the phase" do
    let(:user) { create(:user) }

    before { login_as(user) }

    it "refuses the way the other phase actions do" do
      get box_path

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
      expect(assignments).not_to have_received(:find)
    end
  end

  describe "before the survey exists on the platform" do
    it "redirects to the overview tab" do
      projekt_phase.update_column(:mitmachbox_survey_id, nil)

      get box_path

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end
end
