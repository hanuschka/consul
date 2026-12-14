require "rails_helper"

# Assigning a box to the phase's survey. The platform ends a schedule it would
# replace only after the manager confirmed: its 409 schedule_replace_required
# lists what would end, the form renders again, and "Zeitplan ersetzen"
# resends the request with replace_schedule: true.
describe "Adm Mitmachbox deployments", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:device) do
    { "id" => 5, "serial" => "MMB-V2-0007", "status" => "assigned", "capabilities" => %w[schedule wifi],
      "normal_sync_seconds" => 43_200, "next_sync_by" => nil }
  end
  let(:assignment) do
    { "id" => 42, "device" => device, "status" => "active", "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil }
  end
  let(:assignments) do
    instance_double(Mitmachbox::Resources::Assignments,
                    list: { "data" => [assignment], "meta" => { "total_pages" => 1 } }, find: assignment)
  end
  let(:running_on_box) { [] }
  let(:deployments) do
    list = { "data" => running_on_box, "meta" => { "total_pages" => 1 } }
    instance_double(Mitmachbox::Resources::Deployments, create: { "id" => 20 }, list: list)
  end
  let(:client) { instance_double(Mitmachbox::Client, assignments: assignments, deployments: deployments) }

  let(:create_path) { adm_projekts_phase_mitmachbox_deployments_path(projekt_phase) }
  let(:tab_path) { mitmachbox_deployments_adm_projekts_phase_path(projekt_phase) }
  let(:survey_id) { projekt_phase.mitmachbox_survey_id }
  let(:deployment_params) { { deployment: { assignment_id: "42", location: "Rathaus" } } }

  let(:running) do
    { "id" => 9, "survey_id" => 99, "survey_title" => "Marktplatz", "location" => "Rathaus",
      "starts_at" => "2026-11-01T00:00:00Z", "ends_at" => nil, "windows" => ["Mo–Fr 9:00–12:00"] }
  end
  let(:planned) do
    { "id" => 10, "survey_id" => 98, "survey_title" => "Spielplatz", "location" => nil,
      "starts_at" => "2026-12-15T09:00:00Z", "ends_at" => nil, "windows" => [] }
  end
  let(:replace_required) do
    Mitmachbox::ConflictError.new(http_status: 409, api_code: "schedule_replace_required",
                                  details: { "deployments" => affected })
  end
  let(:affected) { [running] }

  def t_dep(key, **options)
    I18n.t("adm.projekts.mitmachbox.deployments.#{key}", locale: :de, **options)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
    travel_to Time.find_zone("Europe/Berlin").local(2026, 11, 27, 10, 0)
  end

  after { travel_back }

  describe "the new form" do
    let(:new_path) { new_adm_projekts_phase_mitmachbox_deployment_path(projekt_phase, assignment_id: 42) }

    it "does not use Turbo, so a 409 render is shown" do
      get new_path

      expect(Capybara.string(response.body)).to have_css "form[data-turbo='false']"
    end

    it "asks nothing about a schedule before the platform does" do
      get new_path

      body = Capybara.string(response.body)
      expect(body).to have_no_css "input[name='replace_schedule']", visible: :all
      expect(body).to have_no_text "Ersetzt den Zeitplan"
    end

    it "shows the box with its loan as on the tab, assigns with Zuweisen and offers to cancel" do
      get new_path

      body = Capybara.string(response.body)
      expect(body).to have_text "MMB-V2-0007 (seit 01.11.2026)"
      expect(body).to have_css "button[type=submit]", text: t_dep("assign_button")
      expect(body).to have_link t_dep("cancel"), href: tab_path
    end

    context "with another survey running on the box" do
      let(:running_on_box) do
        [{ "id" => 9, "survey_id" => 99, "survey_title" => "Marktplatz", "status" => "active" },
         { "id" => 11, "survey_id" => survey_id, "survey_title" => "Diese", "status" => "active" }]
      end

      it "names it in a quiet line instead of the big general warning" do
        get new_path

        expect(deployments).to have_received(:list)
          .with(assignment_id: "42", status: "active", page: 1, per_page: 200)
        body = Capybara.string(response.body)
        expect(body).to have_text t_dep("replace_running", serial: "MMB-V2-0007", surveys: "„Marktplatz“")
        expect(body).to have_no_text "„Diese“"
        expect(body).to have_no_text t_dep("replace_warning")
        expect(body).to have_no_css ".kern-alert"
      end
    end

    it "warns of nothing when nothing runs on the box" do
      get new_path

      body = Capybara.string(response.body)
      expect(body).to have_no_text t_dep("replace_warning")
      expect(body).to have_no_css ".mmb-replace-note"
    end

    it "keeps the general line when the running deployments cannot be read" do
      allow(deployments).to receive(:list).and_raise(Mitmachbox::ConnectionError.new("down"))

      get new_path

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_css ".mmb-replace-note", text: t_dep("replace_warning")
    end
  end

  describe "creating a deployment" do
    it "sends no replace_schedule on the first try" do
      post create_path, params: deployment_params

      expect(deployments).to have_received(:create)
        .with(assignment_id: "42", survey_id: survey_id, location: "Rathaus", replace_schedule: nil)
      expect(response).to redirect_to(tab_path)
    end

    it "sends replace_schedule: true on the confirmed resend" do
      post create_path, params: deployment_params.merge(replace_schedule: "1")

      expect(deployments).to have_received(:create)
        .with(assignment_id: "42", survey_id: survey_id, location: "Rathaus", replace_schedule: true)
      expect(response).to redirect_to(tab_path)
    end

    context "when the platform asks to confirm replacing a schedule" do
      before { allow(deployments).to receive(:create).and_raise(replace_required) }

      it "renders the form again with status 409, the chosen box and the location kept" do
        post create_path, params: deployment_params

        expect(response).to have_http_status(:conflict)
        body = Capybara.string(response.body)
        expect(body).to have_css "form[data-turbo='false']"
        expect(body).to have_css "input[type=hidden][name='deployment[assignment_id]'][value='42']", visible: :all
        expect(body).to have_css "input[name='deployment[location]'][value='Rathaus']"
        expect(body).to have_text "MMB-V2-0007"
        expect(body).to have_css "input[type=hidden][name='replace_schedule'][value='1']", visible: :all
        expect(body).to have_css "button[type=submit]", text: "Zeitplan ersetzen"
      end

      it "names the one deployment that would end, instead of the general replace warning" do
        post create_path, params: deployment_params

        body = Capybara.string(response.body)
        expect(body).to have_text "Ersetzt den Zeitplan: 1 Einsatz wird beendet."
        expect(body).to have_text "Marktplatz · Rathaus · Mo–Fr 9:00–12:00"
        expect(body).to have_no_text "geplant ab"
        expect(body).to have_no_text t_dep("replace_warning")
      end

      context "with a start the platform sent unreadable" do
        let(:affected) { [planned.merge("starts_at" => "demnächst")] }

        it "leaves out the planned start" do
          post create_path, params: deployment_params

          expect(response).to have_http_status(:conflict)
          expect(Capybara.string(response.body)).to have_text "Spielplatz · ganztags"
          expect(response.body).not_to include "geplant ab"
        end
      end

      [nil, [], "kaputt", [["Marktplatz"]]].each do |listed|
        context "with #{listed.inspect} as the list of deployments that would end" do
          let(:affected) { listed }

          it "still asks to confirm, with the general replace warning and without a list" do
            post create_path, params: deployment_params

            expect(response).to have_http_status(:conflict)
            body = Capybara.string(response.body)
            expect(body).to have_css "input[type=hidden][name='replace_schedule'][value='1']", visible: :all
            expect(body).to have_css "button[type=submit]", text: "Zeitplan ersetzen"
            expect(body).to have_text t_dep("replace_warning")
            expect(body).to have_no_text "Ersetzt den Zeitplan:"
          end
        end
      end

      context "with details that are not a hash" do
        let(:replace_required) do
          Mitmachbox::ConflictError.new(http_status: 409, api_code: "schedule_replace_required", details: [running])
        end

        it "still asks to confirm" do
          post create_path, params: deployment_params

          expect(response).to have_http_status(:conflict)
          expect(Capybara.string(response.body)).to have_css "button[type=submit]", text: "Zeitplan ersetzen"
        end
      end

      context "when the box is no longer among the boxes to assign" do
        before do
          allow(assignments).to receive(:list).and_return({ "data" => [], "meta" => { "total_pages" => 1 } })
        end

        it "returns to the tab with the not-found message instead of asking" do
          post create_path, params: deployment_params

          expect(response).to redirect_to(tab_path)
          expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de)
        end
      end

      context "with two deployments" do
        let(:affected) { [running, planned] }

        it "counts them and shows location, windows and the start of a planned one only when present" do
          post create_path, params: deployment_params

          body = Capybara.string(response.body)
          expect(body).to have_text "Ersetzt den Zeitplan: 2 Einsätze werden beendet."
          expect(body).to have_text "Marktplatz · Rathaus · Mo–Fr 9:00–12:00"
          expect(body).to have_text "Spielplatz · ganztags · geplant ab 15.12.2026"
        end
      end

      context "with survey title and location from the platform" do
        let(:affected) { [running.merge("survey_title" => "<b>Fett</b>", "location" => "<i>x</i>")] }

        it "escapes them" do
          post create_path, params: deployment_params

          expect(response.body).not_to include("<b>Fett</b>")
          expect(response.body).not_to include("<i>x</i>")
          expect(response.body).to include("&lt;b&gt;Fett&lt;/b&gt;")
        end
      end
    end

    it "hands every other conflict to the generic handler" do
      allow(deployments).to receive(:create)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "assignment_inactive"))

      post create_path, params: deployment_params

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to be_present
    end

    it "hands a conflict without a code to the generic handler" do
      allow(deployments).to receive(:create).and_raise(Mitmachbox::ConflictError.new(http_status: 409))

      post create_path, params: deployment_params

      expect(response).to redirect_to(tab_path)
    end

    context "with a box whose next sync is later than the assignment" do
      it "appends the note with the next sync to the notice" do
        device["next_sync_by"] = "2026-11-28T14:07:00+01:00"

        post create_path, params: deployment_params

        expect(flash[:notice]).to eq "#{t_dep("created")} Die Box holt den Einsatz spätestens am 28.11. um 14:15 ab. " \
                                     "Sofort geht es, wenn Sie an der Box die Tasten 1 und 3 zehn Sekunden gedrückt halten."
        expect(assignments).to have_received(:find).with("42")
      end

      it "names no time for a box that is overdue" do
        device["next_sync_by"] = "2026-11-27T08:00:00+01:00"

        post create_path, params: deployment_params

        expect(flash[:notice]).to start_with "#{t_dep("created")} Die Box holt den Einsatz beim nächsten Abgleich ab."
      end

      it "adds no note without a first sync" do
        post create_path, params: deployment_params

        expect(flash[:notice]).to eq t_dep("created")
      end

      it "keeps the plain notice when the box cannot be read afterwards" do
        allow(assignments).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

        post create_path, params: deployment_params

        expect(response).to redirect_to(tab_path)
        expect(flash[:notice]).to eq t_dep("created")
      end

      it "keeps the plain notice when the box's next sync time cannot be read" do
        device["next_sync_by"] = "irgendwann"

        post create_path, params: deployment_params

        expect(response).to redirect_to(tab_path)
        expect(flash[:notice]).to eq t_dep("created")
      end

      it "counts from the start of a loan that begins later, as the platform's survey page does" do
        device["next_sync_by"] = "2026-11-28T14:07:00+01:00"
        assignment["starts_at"] = "2026-12-01T00:00:00Z"

        post create_path, params: deployment_params

        expect(flash[:notice]).to eq t_dep("created")
      end
    end
  end

  describe "when the phase's survey is not in a project of this instance on the platform" do
    let(:foreign_project) { Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project") }
    let(:own) { { "id" => 9, "survey_id" => survey_id, "location" => "Rathaus" } }
    let(:deployments) do
      instance_double(Mitmachbox::Resources::Deployments, find: own, create: nil, update: nil, delete: nil)
    end
    let(:message) do
      "Die Umfrage dieser Phase liegt auf der Mitmachbox-Plattform inzwischen in einem anderen Projekt. " \
        "Boxen, Ergebnisse und Freitexte lassen sich deshalb hier in Consul nicht mehr bearbeiten."
    end
    let(:member_path) { adm_projekts_phase_mitmachbox_deployment_path(projekt_phase, 9) }

    it "says so when assigning a box" do
      allow(deployments).to receive(:create).and_raise(foreign_project)

      post create_path, params: deployment_params

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq message
    end

    it "says so when changing the location" do
      allow(deployments).to receive(:update).and_raise(foreign_project)

      patch member_path, params: { deployment: { location: "Markt" } }

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq message
    end

    it "says so when ending the deployment" do
      allow(deployments).to receive(:delete).and_raise(foreign_project)

      delete member_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq message
    end
  end
end
