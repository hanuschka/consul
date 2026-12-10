require "rails_helper"

# Time windows of the phase's survey on the box page: create, change, delete.
# The platform API is org-wide, so the deployment and window ids from the URL
# are resolved against the box's own deployments of this phase's survey before
# anything is written.
describe "Adm Mitmachbox box time windows", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "capabilities" => %w[schedule wifi],
      "normal_sync_seconds" => 43_200, "next_sync_by" => nil }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil }
  end
  let(:window) do
    { "id" => 1, "kind" => "weekly", "weekdays" => [1, 2, 3, 4, 5], "date" => nil, "starts_at_minute" => 540,
      "ends_at_minute" => 720, "interval" => "haeufig", "label" => "Mo–Fr 9:00–12:00" }
  end
  let(:own_deployment) do
    { "id" => 9, "assignment_id" => 42, "survey_id" => 7, "survey_title" => "Marktplatz", "location" => "Rathaus",
      "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil, "windows" => [window] }
  end
  let(:foreign_deployment) do
    { "id" => 10, "assignment_id" => 42, "survey_id" => 99, "survey_title" => "Fremdumfrage", "location" => nil,
      "status" => "scheduled", "starts_at" => "2026-12-15T00:00:00Z", "ends_at" => nil,
      "windows" => [window.merge("id" => 2, "weekdays" => [6, 7], "label" => "Sa–So 9:00–12:00")] }
  end
  let(:deployments_list) { [own_deployment, foreign_deployment] }

  let(:assignments) { instance_double(Mitmachbox::Resources::Assignments, find: assignment) }
  let(:deployments) do
    instance_double(Mitmachbox::Resources::Deployments,
                    list: { "data" => deployments_list, "meta" => { "total_pages" => 1 } },
                    create: { "id" => 20, "starts_at" => "2026-11-27T10:00:00Z" })
  end
  let(:windows) do
    instance_double(Mitmachbox::Resources::Windows, create: { "id" => 3 }, update: { "id" => 1 }, delete: nil)
  end
  let(:client) do
    instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments, windows: windows)
  end

  let(:box_path) { adm_projekts_phase_mitmachbox_box_path(projekt_phase, 42) }
  let(:tab_path) { mitmachbox_deployments_adm_projekts_phase_path(projekt_phase) }
  let(:new_path) { new_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42) }
  let(:create_path) { adm_projekts_phase_mitmachbox_box_windows_path(projekt_phase, 42) }

  def edit_path(window_id = 1, deployment_id: 9)
    edit_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, window_id, deployment_id: deployment_id)
  end

  def member_path(window_id = 1, deployment_id: 9)
    adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, window_id, deployment_id: deployment_id)
  end

  def t_box(key, **options)
    I18n.t("adm.projekts.mitmachbox.boxes.#{key}", locale: :de, **options)
  end

  let(:not_found_text) { I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de) }
  let(:window_params) do
    { kind: "weekly", weekdays: ["", "1", "3"], date: "", starts_at_minute: "600", ends_at_minute: "660",
      interval: "live", location: "" }
  end
  let(:weekly_body) do
    { kind: "weekly", weekdays: [1, 3], date: nil, starts_at_minute: 600, ends_at_minute: 660, interval: "live" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  describe "the new form" do
    it "shows the defaults: weekly, Monday to Friday, 9:00 to 12:00, normal, and a location field" do
      get new_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "Zeitfenster anlegen"
      expect(body).to have_field "Wiederkehrend", type: "radio", checked: true
      expect(body).to have_field "Einmalig", type: "radio", checked: false
      %w[Mo Di Mi Do Fr].each { |day| expect(body).to have_field day, type: "checkbox", checked: true }
      %w[Sa So].each { |day| expect(body).to have_field day, type: "checkbox", checked: false }
      expect(body).to have_select "Von", selected: "9:00"
      expect(body).to have_select "Bis", selected: "12:00"
      expect(body).to have_select "Intervall", selected: "Normal – alle 12 Std."
      expect(body).to have_field "Standort (optional)"
      expect(body).to have_text t_box("window_form.location_hint")
      expect(body).to have_css "form[data-turbo='false']"
    end

    it "suggests the locations of the box's deployments of every survey, once each, escaped" do
      own_deployment["location"] = "Rathaus"
      foreign_deployment["location"] = "<b>Foyer</b>"
      deployments_list << foreign_deployment.merge("id" => 11, "location" => " rathaus ")

      get new_path

      body = Capybara.string(response.body)
      expect(body).to have_css "input[name='window[location]'][list='window-location-suggestions']"
      expect(body.all("datalist#window-location-suggestions option", visible: :all).map { |option| option[:value] })
        .to eq ["<b>Foyer</b>", "Rathaus"]
      expect(response.body).to include "value=\"&lt;b&gt;Foyer&lt;/b&gt;\""
      expect(response.body).not_to include "<b>Foyer</b>"
    end

    it "has no suggestions list on the form of a fixed deployment" do
      get new_path, params: { deployment_id: 9 }

      expect(Capybara.string(response.body)).not_to have_css "datalist", visible: :all
    end

    it "offers the quarter-hour grid: starts 0:00 to 23:45, ends 0:15 to 24:00" do
      get new_path

      body = Capybara.string(response.body)
      expect(body.all("#window_starts_at_minute option").map(&:text)).to eq((0..1425).step(15).map { |m| format("%d:%02d", m / 60, m % 60) })
      expect(body.all("#window_ends_at_minute option").map(&:text).values_at(0, -1)).to eq ["0:15", "24:00"]
    end

    it "words the normal interval for a box with the shorter normal" do
      device["normal_sync_seconds"] = 7200

      get new_path

      expect(Capybara.string(response.body)).to have_select "Intervall", selected: "Normal – alle 2 Std."
    end

    it "fixes the deployment when one of this survey is named, without a location field" do
      get new_path, params: { deployment_id: 9 }

      body = Capybara.string(response.body)
      expect(body).to have_text "Marktplatz · Rathaus"
      expect(body).to have_css "input[type=hidden][name=deployment_id][value='9']", visible: :all
      expect(body).not_to have_field "Standort (optional)"
    end

    it "redirects to the box page when the box lacks the schedule capability" do
      device["capabilities"] = %w[wifi]

      get new_path

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.schedule_unsupported", locale: :de)
    end

    it "redirects to the tab for an ended loan, which the tab does not list either" do
      assignment["status"] = "ended"

      get new_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq not_found_text
    end

    it "refuses a deployment id of another survey" do
      get new_path, params: { deployment_id: 10 }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
    end
  end

  describe "create" do
    it "adds the window to the own deployment with the same location, ignoring case and spaces" do
      post create_path, params: { window: window_params.merge(location: "  rathaus ") }

      expect(windows).to have_received(:create).with(9, weekly_body)
      expect(deployments).not_to have_received(:create)
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "Zeitfenster angelegt."
    end

    it "starts a deployment with the window when no own deployment has that location" do
      post create_path, params: { window: window_params.merge(location: " Bibliothek ") }

      expect(deployments).to have_received(:create)
        .with(assignment_id: 42, survey_id: projekt_phase.mitmachbox_survey_id, location: "Bibliothek", windows: [weekly_body])
      expect(windows).not_to have_received(:create)
      expect(flash[:notice]).to eq "Zeitfenster angelegt."
    end

    it "starts a deployment without location when none is given and no own deployment has none" do
      post create_path, params: { window: window_params }

      expect(deployments).to have_received(:create)
        .with(assignment_id: 42, survey_id: projekt_phase.mitmachbox_survey_id, location: nil, windows: [weekly_body])
    end

    it "does not join the deployment of another survey at the same location" do
      foreign_deployment["location"] = "Bibliothek"

      post create_path, params: { window: window_params.merge(location: "Bibliothek") }

      expect(deployments).to have_received(:create).with(hash_including(location: "Bibliothek", survey_id: projekt_phase.mitmachbox_survey_id))
      expect(windows).not_to have_received(:create)
    end

    it "does not join an ended deployment" do
      deployments_list.unshift(own_deployment.merge("id" => 8, "location" => "Bibliothek", "status" => "ended"))

      post create_path, params: { window: window_params.merge(location: "Bibliothek") }

      expect(deployments).to have_received(:create)
      expect(windows).not_to have_received(:create)
    end

    it "adds to the deployment named by deployment_id" do
      own_deployment["location"] = "Anderswo"

      post create_path, params: { deployment_id: 9, window: window_params.merge(location: "Bibliothek") }

      expect(windows).to have_received(:create).with(9, weekly_body)
      expect(deployments).not_to have_received(:create)
    end

    it "refuses a deployment id of another survey and writes nothing" do
      post create_path, params: { deployment_id: 10, window: window_params }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:create)
      expect(deployments).not_to have_received(:create)
    end

    it "refuses a deployment id the box does not have" do
      post create_path, params: { deployment_id: 999, window: window_params }

      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:create)
    end

    it "sends a one-off window with its date and empty weekdays" do
      post create_path, params: { window: window_params.merge(kind: "once", date: "2026-12-24", weekdays: ["", "1"], location: "Rathaus") }

      expect(windows).to have_received(:create)
        .with(9, hash_including(kind: "once", date: "2026-12-24", weekdays: []))
    end

    it "re-renders with 422 and keeps the values when the form is incomplete, and writes nothing" do
      post create_path, params: { window: window_params.merge(weekdays: [""], interval: "haeufig", starts_at_minute: "840",
                                                              ends_at_minute: "900", location: "Foyer") }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_text "Bitte wählen Sie mindestens einen Wochentag."
      expect(body).to have_select "Von", selected: "14:00"
      expect(body).to have_select "Bis", selected: "15:00"
      expect(body).to have_select "Intervall", selected: "Häufig – alle 15 Min."
      expect(body).to have_field "Standort (optional)", with: "Foyer"
      expect(windows).not_to have_received(:create)
      expect(deployments).not_to have_received(:create)
    end

    it "asks for a date of a one-off window" do
      post create_path, params: { window: window_params.merge(kind: "once", date: "") }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_text "Bitte wählen Sie ein Datum."
      expect(body).to have_field "Einmalig", type: "radio", checked: true
    end

    it "says the end must be after the start" do
      post create_path, params: { window: window_params.merge(starts_at_minute: "720", ends_at_minute: "720") }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text "Das Ende muss nach dem Beginn liegen."
    end

    it "re-renders the platform's overlap sentence naming the other survey, with the values kept" do
      error = Mitmachbox::ValidationError.new(
        http_status: 422, api_code: "schedule_overlap",
        api_message: "Das Zeitfenster überschneidet sich mit Mo–Fr 9:00–12:00 von „Fremdumfrage“."
      )
      allow(windows).to receive(:create).and_raise(error)

      post create_path, params: { window: window_params.merge(kind: "once", date: "2026-12-24", interval: "haeufig", location: "Rathaus") }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_text "überschneidet sich mit Mo–Fr 9:00–12:00 von „Fremdumfrage“"
      expect(body).to have_field "Einmalig", type: "radio", checked: true
      expect(body).to have_field "Datum", with: "2026-12-24"
      expect(body).to have_select "Von", selected: "10:00"
      expect(body).to have_select "Intervall", selected: "Häufig – alle 15 Min."
      expect(body).to have_css "form[data-turbo='false']"
      expect(flash[:notice]).to be_blank
    end

    it "re-renders a rejected new deployment too" do
      error = Mitmachbox::ValidationError.new(http_status: 422, api_code: "window_outside_period",
                                              api_message: "Das Datum liegt außerhalb des Einsatzes.")
      allow(deployments).to receive(:create).and_raise(error)

      post create_path, params: { window: window_params.merge(location: "Foyer") }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text "Das Datum liegt außerhalb des Einsatzes."
    end

    it "returns to the box page with the error for any other platform error" do
      allow(windows).to receive(:create).and_raise(Mitmachbox::ConnectionError.new)

      post create_path, params: { window: window_params.merge(location: "Rathaus") }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
    end

    context "when the phase's survey is not in a project of this instance on the platform" do
      let(:foreign_project) { Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project") }
      let(:deployment_foreign_text) do
        "Die Umfrage dieser Phase liegt auf der Mitmachbox-Plattform inzwischen in einem anderen Projekt. " \
          "Boxen, Ergebnisse und Freitexte lassen sich deshalb hier in Consul nicht mehr bearbeiten."
      end

      it "says so on the box page for a window of the fixed deployment, and the box page renders" do
        allow(windows).to receive(:create).and_raise(foreign_project)
        allow(client).to receive(:wifi_networks)
          .and_return(instance_double(Mitmachbox::Resources::WifiNetworks, list: { "data" => [] }))

        post create_path, params: { deployment_id: 9, window: window_params }

        expect(response).to redirect_to(box_path)
        expect(flash[:alert]).to eq deployment_foreign_text
        follow_redirect!
        expect(response).to have_http_status(:ok)
        expect(response.body).to include deployment_foreign_text
      end

      it "says so for a window that would start a new deployment" do
        allow(deployments).to receive(:create).and_raise(foreign_project)

        post create_path, params: { window: window_params.merge(location: "Bibliothek") }

        expect(response).to redirect_to(box_path)
        expect(flash[:alert]).to eq deployment_foreign_text
      end
    end

    it "re-renders a time off the quarter-hour grid, and writes nothing" do
      post create_path, params: { window: window_params.merge(starts_at_minute: "605", ends_at_minute: "700") }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text "Bitte wählen Sie eine Uhrzeit im Viertelstundentakt."
      expect(windows).not_to have_received(:create)
      expect(deployments).not_to have_received(:create)
    end

    it "refuses a request without the window's fields, and writes nothing" do
      expect { post create_path, params: { location: "Rathaus" } }.to raise_error(ActionController::ParameterMissing)

      expect(windows).not_to have_received(:create)
      expect(deployments).not_to have_received(:create)
    end

    it "redirects to the box page when the box lacks the schedule capability, writing nothing" do
      device["capabilities"] = []

      post create_path, params: { window: window_params }

      expect(response).to redirect_to(box_path)
      expect(windows).not_to have_received(:create)
      expect(deployments).not_to have_received(:create)
    end

    context "with the plan over the 4 MB budget after the save" do
      let(:busy_window) do
        window.merge("id" => 5, "interval" => "live", "starts_at_minute" => 0, "ends_at_minute" => 1440,
                     "weekdays" => [1, 2, 3, 4, 5, 6, 7], "label" => "täglich 0:00–24:00")
      end

      it "appends the warning, from a second read of the box's deployments" do
        busy = own_deployment.merge("windows" => [window, busy_window])
        allow(deployments).to receive(:list).and_return(
          { "data" => [own_deployment], "meta" => { "total_pages" => 1 } },
          { "data" => [busy], "meta" => { "total_pages" => 1 } }
        )

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to start_with "Zeitfenster angelegt. Dieser Zeitplan braucht über Mobilfunk etwa "
        expect(flash[:notice]).to end_with "mehr als das Budget von 4 MB – live wird dann gedrosselt."
        expect(deployments).to have_received(:list).twice
      end

      it "keeps the plain notice when the plan is within the budget" do
        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end

      it "still reports the save when the second read fails" do
        reads = 0
        allow(deployments).to receive(:list) do
          reads += 1
          raise Mitmachbox::ConnectionError.new if reads > 1

          { "data" => [own_deployment], "meta" => { "total_pages" => 1 } }
        end

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(response).to redirect_to(box_path)
        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end
    end

    context "with a box that syncs later than the window starts" do
      around { |example| travel_to(Time.find_zone("Europe/Berlin").local(2026, 11, 27, 10, 0)) { example.run } }

      # Friday 10:00: the window runs right now.
      let(:window_params) do
        { kind: "weekly", weekdays: ["", "1", "2", "3", "4", "5"], date: "", starts_at_minute: "600",
          ends_at_minute: "660", interval: "live", location: "" }
      end

      it "appends the platform's note with the next sync, rounded up to the quarter hour" do
        device["next_sync_by"] = "2026-11-28T14:07:00+01:00"

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to eq "Zeitfenster angelegt. Die Box holt den Einsatz spätestens am 28.11. um 14:15 ab. " \
                                     "Sofort geht es, wenn Sie an der Box die Tasten 1 und 3 zehn Sekunden gedrückt halten."
      end

      it "names no time for a box that is overdue" do
        device["next_sync_by"] = "2026-11-27T08:00:00+01:00"

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to start_with "Zeitfenster angelegt. Die Box holt den Einsatz beim nächsten Abgleich ab."
      end

      it "adds no note when the window starts only after the box's next sync" do
        device["next_sync_by"] = "2026-11-27T12:00:00+01:00"

        post create_path, params: { window: window_params.merge(kind: "once", date: "2026-12-24", location: "Rathaus") }

        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end

      it "counts the deployment's own later start as the start of the window" do
        device["next_sync_by"] = "2026-11-28T14:07:00+01:00"
        own_deployment["starts_at"] = "2026-12-20T00:00:00Z"

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end

      it "adds no note without a first sync" do
        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end

      it "still reports the save when the box's next sync time cannot be read" do
        device["next_sync_by"] = "morgen früh"

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(response).to redirect_to(box_path)
        expect(flash[:notice]).to eq "Zeitfenster angelegt."
      end

      it "ignores an unreadable start of the deployment" do
        device["next_sync_by"] = "2026-11-28T14:07:00+01:00"
        own_deployment["starts_at"] = "bald"

        post create_path, params: { window: window_params.merge(location: "Rathaus") }

        expect(response).to redirect_to(box_path)
        expect(flash[:notice]).to start_with "Zeitfenster angelegt. Die Box holt den Einsatz spätestens am 28.11. um 14:15 ab."
      end
    end
  end

  describe "the edit form" do
    it "prefills from the window and fixes the deployment" do
      get edit_path

      expect(response).to have_http_status(:ok)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "Zeitfenster ändern"
      expect(body).to have_text "Marktplatz · Rathaus"
      expect(body).to have_field "Wiederkehrend", type: "radio", checked: true
      %w[Mo Di Mi Do Fr].each { |day| expect(body).to have_field day, type: "checkbox", checked: true }
      expect(body).to have_select "Von", selected: "9:00"
      expect(body).to have_select "Bis", selected: "12:00"
      expect(body).to have_select "Intervall", selected: "Häufig – alle 15 Min."
      expect(body).not_to have_field "Standort (optional)"
      expect(body).to have_css "form[action='#{adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, 1)}'][data-turbo='false']"
    end

    it "prefills a one-off window with its date" do
      window.merge!("kind" => "once", "date" => "2026-12-24", "weekdays" => [])

      get edit_path

      body = Capybara.string(response.body)
      expect(body).to have_field "Einmalig", type: "radio", checked: true
      expect(body).to have_field "Datum", with: "2026-12-24"
    end

    it "refuses a window of a deployment of another survey" do
      get edit_path(2, deployment_id: 10)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
    end

    it "refuses a window id the deployment does not have" do
      get edit_path(2)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
    end

    it "refuses a missing deployment id" do
      get edit_adm_projekts_phase_mitmachbox_box_window_path(projekt_phase, 42, 1)

      expect(flash[:alert]).to eq not_found_text
    end
  end

  describe "update" do
    it "changes the window and says so" do
      patch member_path, params: { window: window_params }

      expect(windows).to have_received(:update).with(9, 1, weekly_body)
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "Zeitfenster gespeichert."
    end

    it "clears the date of a window turned weekly" do
      patch member_path, params: { window: window_params.merge(date: "2026-12-24") }

      expect(windows).to have_received(:update).with(9, 1, hash_including(kind: "weekly", date: nil, weekdays: [1, 3]))
    end

    it "clears the weekdays of a window turned one-off" do
      patch member_path, params: { window: window_params.merge(kind: "once", date: "2026-12-24") }

      expect(windows).to have_received(:update).with(9, 1, hash_including(kind: "once", date: "2026-12-24", weekdays: []))
    end

    it "re-renders the platform's rejection with 422 and the values kept" do
      error = Mitmachbox::ValidationError.new(http_status: 422, api_code: "schedule_overlap",
                                              api_message: "Überschneidung mit „Fremdumfrage“.")
      allow(windows).to receive(:update).and_raise(error)

      patch member_path, params: { window: window_params }

      expect(response).to have_http_status(:unprocessable_entity)
      body = Capybara.string(response.body)
      expect(body).to have_css "h1", text: "Zeitfenster ändern"
      expect(body).to have_text "Überschneidung mit „Fremdumfrage“."
      expect(body).to have_select "Von", selected: "10:00"
      expect(body).to have_select "Intervall", selected: "Live – jede Minute"
    end

    it "re-renders an incomplete form without writing" do
      patch member_path, params: { window: window_params.merge(weekdays: [""]) }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text "Bitte wählen Sie mindestens einen Wochentag."
      expect(windows).not_to have_received(:update)
    end

    it "refuses a window of a deployment of another survey and writes nothing" do
      patch member_path(2, deployment_id: 10), params: { window: window_params }

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:update)
    end

    it "refuses a window id the deployment does not have" do
      patch member_path(2), params: { window: window_params }

      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:update)
    end
  end

  describe "destroy" do
    it "deletes the window and says so" do
      delete member_path

      expect(windows).to have_received(:delete).with(9, 1)
      expect(response).to redirect_to(box_path)
      expect(flash[:notice]).to eq "Zeitfenster gelöscht."
    end

    it "shows the platform's refusal of the last window on the box page and leaves the window" do
      error = Mitmachbox::ValidationError.new(
        http_status: 422, api_code: "schedule_overlap",
        api_message: "Ohne Zeitfenster liefe der Einsatz ganztags. Das überschneidet sich mit „Fremdumfrage“."
      )
      allow(windows).to receive(:delete).and_raise(error)

      delete member_path

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to include "Ohne Zeitfenster liefe der Einsatz ganztags."
      expect(flash[:notice]).to be_blank
    end

    it "refuses a window of a deployment of another survey and deletes nothing" do
      delete member_path(2, deployment_id: 10)

      expect(response).to redirect_to(box_path)
      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:delete)
    end

    it "refuses a window id the deployment does not have" do
      delete member_path(2)

      expect(flash[:alert]).to eq not_found_text
      expect(windows).not_to have_received(:delete)
    end

    it "deletes nothing on a box without the schedule capability" do
      device["capabilities"] = %w[wifi]

      delete member_path

      expect(response).to redirect_to(box_path)
      expect(windows).not_to have_received(:delete)
    end
  end

  describe "without the right to update the phase" do
    let(:user) { create(:user) }

    before { login_as(user) }

    it "refuses the way the other phase actions do, writing nothing" do
      post create_path, params: { window: window_params }

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
      expect(windows).not_to have_received(:create)
      expect(assignments).not_to have_received(:find)
    end
  end

  describe "before the survey exists on the platform" do
    it "redirects to the overview tab" do
      projekt_phase.update_column(:mitmachbox_survey_id, nil)

      get new_path

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end
end
