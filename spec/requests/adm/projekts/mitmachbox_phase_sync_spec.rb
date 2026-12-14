require "rails_helper"

describe "Adm Mitmachbox phase sync", type: :request do
  let(:foreign_project_notice) do
    "Gespeichert. Titel und Laufzeit gelten nur hier in Consul: Die Umfrage liegt auf der " \
      "Mitmachbox-Plattform inzwischen in einem anderen Projekt und wurde dort nicht geändert."
  end

  let(:admin) { create(:administrator).user }
  let(:phase) { create(:mitmachbox_phase) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    login_as(admin)
  end

  describe "saving the duration" do
    def save_duration(attributes = { start_date: "2026-12-01" })
      patch adm_projekts_phase_path(phase),
            params: { phase.model_name.param_key => attributes, locale: "de" },
            headers: { "Turbo-Frame" => "duration__dates", "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "persists the date and syncs the survey with its run dates as the acting admin" do
      expect(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .with(projekt_phase: phase, acting_user: admin, include_schedule: true).and_return(ServiceResult.success)

      save_duration

      expect(response).to have_http_status(:ok)
      expect(phase.reload.start_date).to eq Date.new(2026, 12, 1)
      expect(response.body).not_to include("nicht aktualisiert")
    end

    it "syncs when only the end date is saved" do
      expect(Mitmachbox::SyncRemoteSurveyService).to receive(:call).and_return(ServiceResult.success)

      save_duration(end_date: "2026-12-31")
    end

    it "keeps the saved date and shows a warning when the platform is unreachable" do
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .and_return(ServiceResult.failure(error: Mitmachbox::ConnectionError.new("down")))

      save_duration

      expect(response).to have_http_status(:ok)
      expect(phase.reload.start_date).to eq Date.new(2026, 12, 1)
      expect(response.body).to include("Die Mitmachbox-Plattform wurde nicht aktualisiert")
      expect(response.body).to include(%(target="flash-messages"))
    end

    it "says that title and run dates were not changed on the platform when the project belongs elsewhere" do
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .and_return(ServiceResult.new(success: true, note: :foreign_project))

      save_duration

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(foreign_project_notice)
      expect(response.body).not_to include("nicht aktualisiert")
    end

    it "does not sync when the phase could not be saved" do
      allow_any_instance_of(ProjektPhase::MitmachboxPhase).to receive(:update).and_return(false)
      expect(Mitmachbox::SyncRemoteSurveyService).not_to receive(:call)

      save_duration

      expect(response).to have_http_status(:ok)
    end

    it "does not sync for a phase of another type" do
      proposal_phase = create(:proposal_phase)
      expect(Mitmachbox::SyncRemoteSurveyService).not_to receive(:call)

      patch adm_projekts_phase_path(proposal_phase),
            params: { proposal_phase.model_name.param_key => { start_date: "2026-12-01" } },
            headers: { "Turbo-Frame" => "duration__dates", "Accept" => "text/vnd.turbo-stream.html" }
    end
  end

  describe "the general settings of a Mitmachbox phase" do
    it "redirects permanently to the overview tab" do
      get general_settings_adm_projekts_phase_path(phase)

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(phase))
    end
  end

  describe "saving the naming through the attribute endpoint" do
    def rename(record, name)
      patch adm_attribute_path(record_type: "projekt_phase", id: record.id),
            params: {
              locale: "de",
              attribute: "phase_tab_name",
              kind: "string",
              field_token: Adm::AttributeEditorToken.generate(record, "phase_tab_name", "string"),
              record.model_name.param_key => { phase_tab_name: name }
            }
    end

    it "syncs title and project of a Mitmachbox phase, without the run dates" do
      expect(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .with(projekt_phase: phase, acting_user: admin, include_schedule: false).and_return(ServiceResult.success)

      rename(phase, "Neuer Name")

      expect(response).to have_http_status(:ok)
      expect(phase.reload.phase_tab_name).to eq "Neuer Name"
    end

    it "keeps the new name and shows a warning when the platform is unreachable" do
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .and_return(ServiceResult.failure(error: Mitmachbox::ConnectionError.new("down")))

      rename(phase, "Neuer Name")

      expect(response).to have_http_status(:ok)
      expect(phase.reload.phase_tab_name).to eq "Neuer Name"
      expect(response.body).to include("Die Mitmachbox-Plattform wurde nicht aktualisiert")
    end

    it "shows the foreign project notice instead of a warning" do
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .and_return(ServiceResult.new(success: true, note: :foreign_project))

      rename(phase, "Neuer Name")

      expect(response.body).to include(foreign_project_notice)
      expect(response.body).not_to include("nicht aktualisiert")
    end

    it "does not sync a proposal phase" do
      proposal_phase = create(:proposal_phase)
      expect(Mitmachbox::SyncRemoteSurveyService).not_to receive(:call)

      rename(proposal_phase, "Neuer Name")

      expect(response).to have_http_status(:ok)
    end
  end
end
