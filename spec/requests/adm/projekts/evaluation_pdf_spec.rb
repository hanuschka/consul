require "rails_helper"

describe "Projekt evaluation PDF in /adm" do
  let(:projekt) { create(:projekt) }
  let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }

  before do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
    create(:proposal, projekt_phase: proposal_phase)
    login_as(create(:administrator).user)
  end

  context "with a completed evaluation" do
    before { ProjektEvaluations::GenerateEvaluation.call(projekt) }

    it "prints the whole evaluation in Chrome and sends it as a download" do
      get evaluation_pdf_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/pdf"
      expect(response.body).to start_with "%PDF"
      expect(response.headers["Content-Disposition"])
        .to include("attachment", "evaluation_#{projekt.id}_#{Time.current.strftime("%Y%m%d")}.pdf")
    end

    it "prints only the chosen phase and sections" do
      get evaluation_pdf_adm_projekts_projekt_path(projekt), params: {
        pdf_options: {
          phase_ids: [proposal_phase.id],
          sections: { proposal_phase.id.to_s => %w[kpis timeline] },
          include_report: "0"
        }
      }

      expect(response).to have_http_status(:ok)
      expect(response.body).to start_with "%PDF"
    end

    it "shows the options page for the PDF" do
      get evaluation_pdf_options_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)

      expect(response).to have_http_status(:ok)
    end

    it "answers 503 when Chrome cannot render the PDF" do
      allow(Grover).to receive(:new).and_raise(Grover::JavaScript::Error, "Chrome missing")

      get evaluation_pdf_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to eq("error" => "renderer_unavailable")
    end
  end

  it "sends the admin back to the evaluation while there is no completed evaluation" do
    get evaluation_pdf_adm_projekts_projekt_path(projekt)

    expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)
  end
end
