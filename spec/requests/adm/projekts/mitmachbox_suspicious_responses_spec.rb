require "rails_helper"

# Removing the extra responses of the suspicious duplicates on the results tab
# of a Mitmachbox phase: the platform computes the groups itself and keeps the
# first response of each, the request carries no ids.
describe "Adm Mitmachbox suspicious duplicates removal", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey_id) { projekt_phase.mitmachbox_survey_id }
  let(:tab_path) { mitmachbox_results_adm_projekts_phase_path(projekt_phase) }
  let(:remove_path) { adm_projekts_phase_mitmachbox_suspicious_responses_path(projekt_phase) }

  let(:removed) { 5 }
  let(:answer) { { "min_group" => 3, "series_gap_seconds" => 30, "extra_count" => 0, "groups" => [], "removed" => removed } }
  let(:suspicious_resource) { instance_double(Mitmachbox::Resources::SuspiciousResponses, remove: answer) }
  let(:client) { instance_double(Mitmachbox::Client, suspicious_responses: suspicious_resource) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_sus(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_results.suspicious.#{key}", locale: :de, **options)
  end

  def t_err(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  describe "DELETE" do
    it "removes through the platform, which carries no ids" do
      delete remove_path

      expect(suspicious_resource).to have_received(:remove).with(survey_id)
    end

    it "says how many were removed and returns to the results tab" do
      delete remove_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "5 mehrfache Antworten entfernt."
    end

    context "with one removed response" do
      let(:removed) { 1 }

      it "uses the singular" do
        delete remove_path

        expect(flash[:notice]).to eq "1 mehrfache Antwort entfernt."
      end
    end

    it "keeps the filter parameters in the redirect" do
      delete remove_path, params: { channel: "loc:Rathaus", language: "de", basis: "confirmed", view: "hourly", day: "2026-11-26" }

      expect(response).to redirect_to(
        mitmachbox_results_adm_projekts_phase_path(projekt_phase, channel: "loc:Rathaus", language: "de", basis: "confirmed",
                                                                  view: "hourly", day: "2026-11-26")
      )
    end

    it "keeps the web channel and the language only" do
      delete remove_path, params: { channel: "web", language: "tr" }

      expect(response).to redirect_to(mitmachbox_results_adm_projekts_phase_path(projekt_phase, channel: "web", language: "tr"))
    end

    it "drops parameters the filter does not know" do
      delete remove_path, params: { channel: "loc:Rathaus", evil: "1", language: "\"><x" }

      expect(response).to redirect_to(mitmachbox_results_adm_projekts_phase_path(projekt_phase, channel: "loc:Rathaus"))
    end

    it "expires the cached figures of the survey" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)
      Mitmachbox::ResultsCache.fetch(survey_id, :suspicious) { :stale }

      delete remove_path

      expect(Mitmachbox::ResultsCache.fetch(survey_id, :suspicious) { :fresh }).to eq :fresh
    end

    describe "when the platform refuses" do
      def failure_with(error)
        allow(suspicious_resource).to receive(:remove).and_raise(error)
        delete remove_path, params: { language: "de" }
      end

      let(:tab_with_filter) { mitmachbox_results_adm_projekts_phase_path(projekt_phase, language: "de") }

      it "explains a survey of no project of this instance" do
        failure_with(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

        expect(response).to redirect_to(tab_with_filter)
        expect(flash[:alert]).to eq t_err("deployment_foreign_project")
        expect(flash[:notice]).to be_nil
      end

      it "says the removal failed and why for a connection error" do
        failure_with(Mitmachbox::ConnectionError.new)

        expect(response).to redirect_to(tab_with_filter)
        expect(flash[:alert]).to eq "#{t_sus('failed')} #{t_err('connection')}"
      end

      it "never repeats a free platform message for a validation or conflict error" do
        failure_with(Mitmachbox::ValidationError.new(http_status: 422, api_code: "x", api_message: "Secret details"))
        expect(flash[:alert]).to eq t_sus("failed")

        failure_with(Mitmachbox::ConflictError.new(http_status: 409, api_code: "y", api_message: "Other details"))
        expect(flash[:alert]).to eq t_sus("failed")
      end

      it "says it failed for any other platform error" do
        failure_with(Mitmachbox::ApiError.new(http_status: 503))

        expect(response).to redirect_to(tab_with_filter)
        expect(flash[:alert]).to eq "#{t_sus('failed')} #{t_err('generic')}"
      end

      it "does not expire the cached figures when nothing was removed" do
        store = ActiveSupport::Cache::MemoryStore.new
        allow(Rails).to receive(:cache).and_return(store)
        Mitmachbox::ResultsCache.fetch(survey_id, :suspicious) { :kept }

        failure_with(Mitmachbox::ConnectionError.new)

        expect(Mitmachbox::ResultsCache.fetch(survey_id, :suspicious) { :fresh }).to eq :kept
      end
    end
  end

  describe "rights and prerequisites" do
    context "without the right to update the phase" do
      let(:manager) { create(:projekt_manager) }

      before do
        create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
        login_as(manager.user)
      end

      it "refuses and removes nothing" do
        delete remove_path

        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq I18n.t("adm.not_authorized", locale: manager.user.locale.presence || I18n.default_locale)
        expect(suspicious_resource).not_to have_received(:remove)
      end
    end

    context "without a survey on the platform" do
      before { projekt_phase.update_column(:mitmachbox_survey_id, nil) }

      it "redirects to the overview tab and removes nothing" do
        delete remove_path

        expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
        expect(suspicious_resource).not_to have_received(:remove)
      end
    end
  end
end
