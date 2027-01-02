require "rails_helper"

describe "Themes of the statements of a phase outside their page", type: :request do
  include_context "statements pages"

  let!(:theme) { new_theme("Schatten", summary: "Es ist <b>heiß</b>.") }

  before { read_proposal(phase, "Baum", theme: theme) }

  describe "the download" do
    def download(format)
      get download_adm_projekts_phase_evaluation_statements_path(phase, format: format)
    end

    it "sends every format as a file" do
      { pdf: "%PDF", docx: "PK", odt: "PK", csv: "\"Thema\"" }.each do |format, start|
        download(format)

        expect(response).to have_http_status(:ok)
        expect(response.headers["Content-Disposition"]).to include("attachment", "aussagen.#{format}")
        expect(response.headers["Cache-Control"]).to include("no-store")
        expect(response.body).to start_with(start)
      end
    end

    it "is offered on the page" do
      expect(page(overview_path)).to have_css("a[href$='download.csv']", text: "Tabelle (CSV)")
    end

    it "does not exist in other formats" do
      download(:xlsx)

      expect(response).to have_http_status(:not_found)
    end

    it "waits for the end of a run" do
      phase.update!(evaluation_statements_status: :processing)
      allow(EvaluationStatements::Run).to receive(:running?).and_return(true)
      download(:csv)

      expect(response).to redirect_to(overview_path)
    end

    it "is closed to a projekt manager of another projekt" do
      logout
      login_as(create(:projekt_manager).user)
      download(:csv)

      expect(response.body).not_to include("Schatten")
      expect(response).not_to have_http_status(:ok)
    end
  end

  describe "the PDF report" do
    let(:projekt) { phase.projekt }

    before do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)
      ProjektEvaluations::GenerateEvaluation.call(projekt)
    end

    def printed(**params)
      html = nil
      allow(Grover).to receive(:new) do |document, **_options|
        html = document
        instance_double(Grover, to_pdf: "%PDF-1.4")
      end
      get evaluation_pdf_adm_projekts_projekt_path(projekt), params: params
      Capybara.string(html)
    end

    it "prints an approved theme with its figures, never a draft" do
      expect(printed).to have_no_css("[data-section=themes]")

      theme.approve!(admin)
      new_theme("Leer", approved_at: Time.current)
      section = printed.find("[data-section=themes]")

      expect(section.all(".insight-title").map(&:text)).to eq(["Schatten"])
      expect(section).to have_text("1 Aussage von 1 Person").and have_text("Es ist <b>heiß</b>.")
    end

    it "leaves it out when it was not chosen" do
      theme.approve!(admin)
      choice = { phase_ids: [phase.id], sections: { phase.id.to_s => ["kpis"] }}

      expect(printed(pdf_options: choice)).to have_no_css("[data-section=themes]")
    end

    it "shows the section among the choices, but not on the page of the phase" do
      theme.approve!(admin)

      expect(page(evaluation_pdf_options_adm_projekts_projekt_path(projekt)))
        .to have_field("Themen in den Beiträgen", checked: true)
      path = evaluation_adm_projekts_phase_path(phase, tab: "ai")
      expect(page(path)).to have_no_css("[data-section=themes]")
    end
  end
end
