require "rails_helper"

# The themes the analysis forms by itself and the ones somebody approved are two
# versions of one section. Nobody ever sees both.
describe "The section with the themes of a phase", :evaluation_statements, type: :request do
  include_context "statements pages"

  let(:projekt) { phase.projekt }
  let(:theme) { new_theme("Schatten", summary: "Es ist heiß.") }
  let(:review) { "Themen prüfen und freigeben" }
  let(:note) { "Automatisch gebildet, nicht geprüft" }
  let(:automatic) { "[data-section=topic_clustering]" }
  let(:approved) { "[data-section=themes]" }

  before do
    proposal = read_proposal(phase, "Baum", theme: theme, title: "Zebrastreifen")
    store_evaluation(phase, "topic_clustering" => [
      { "name" => "Verkehr", "subtopics" => [{ "name" => "Queren", "resource_ids" => [proposal.id] }] }
    ])
  end

  def store_evaluation(projekt_phase, ai_stats)
    evaluation = ProjektEvaluation.find_or_create_by!(projekt: projekt_phase.projekt)
    evaluation.update!(status: :completed, generated_at: Time.current)
    data = { "phase_id" => projekt_phase.id, "phase_title" => "Ideen", "phase_type" => projekt_phase.type,
             "stats" => {}, "ai_stats" => ai_stats, "ai_generated_at" => Time.current.iso8601 }
    evaluation.projekt_phase_evaluations.create!(projekt_phase: projekt_phase, status: :completed,
                                                 generated_at: Time.current, data: data)
  end

  def approve
    theme.update!(approved_at: 1.minute.from_now, approved_by: admin)
  end

  def evaluation_page(projekt_phase = phase)
    page(evaluation_adm_projekts_phase_path(projekt_phase, tab: "ai"))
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

  def projekt_page
    tab_params = { format: :js, locale: :de, section: "ai_evaluation" }
    get projekt_phase_footer_tab_page_path(projekt.page, phase, tab_params), xhr: true
    Capybara.string(response.body.gsub("\\n", "\n").gsub("\\/", "/").gsub(/\\(["'])/, '\1'))
  end

  describe "in the evaluation" do
    it "shows the automatic themes with a note and the way to check them" do
      section = evaluation_page.find("custom-tab-panel[for='ai'] #{automatic}")

      expect(section).to have_css("h3", text: /\A\s*Themen\s*\z/)
        .and have_text(note)
        .and have_text("Zebrastreifen")
        .and have_css("a[href='#{overview_path}']", text: review)
      expect(section).to have_css("a[href*='clustering']")
    end

    it "replaces them with the approved ones, and brings them back without any" do
      approve
      html = evaluation_page
      expect(html).to have_no_css(automatic)
      expect(html).to have_no_text(note)
      section = html.find("custom-tab-panel[for='ai'] #{approved}")
      expect(section).to have_css(".insight-title", text: "Schatten")
        .and have_css("a[href='#{overview_path}']", text: review)

      theme.withdraw_approval!
      html = evaluation_page
      expect(html).to have_css(automatic)
      expect(html).to have_no_css(".insight-title", text: "Schatten")
    end

    it "shows the automatic themes without the button while the function is off" do
      approve
      Setting["ai.evaluation_statements"] = ""
      html = evaluation_page

      expect(html.find(automatic)).to have_css("h3", text: /\A\s*Themen\s*\z/).and have_text(note)
      expect(html).to have_no_text(review)
      expect(html).to have_no_css(approved)
    end

    it "shows only the way to check them in a comment phase until a theme is approved" do
      comment_phase = create(:comment_phase, projekt: projekt, active: true)
      store_evaluation(comment_phase, "summary" => "Kurz.", "topic_clustering" => [
        { "name" => "Verkehr", "subtopics" => [{ "name" => "Queren", "resource_ids" => [1] }] }
      ])
      section = evaluation_page(comment_phase).find("custom-tab-panel[for='ai'] #{approved}")

      expect(section)
        .to have_css("a[href='#{adm_projekts_phase_evaluation_statements_path(comment_phase)}']",
                     text: review)
        .and have_no_css(".insight-card")
        .and have_no_text(note)
    end

    it "names the groups as themes when they were not updated, unless approved ones are shown" do
      row = phase.projekt_phase_evaluation
      notes = { "analysis_notes" => { "failed" => ["topic_clustering"] }}
      row.update!(data: row.data.merge("ai_stats" => row.data["ai_stats"].merge(notes)))
      expect(evaluation_page).to have_css(".kern-alert--warning", text: "Nicht aktualisiert: Themen.")

      approve
      expect(evaluation_page).to have_no_css(".kern-alert--warning", text: "Nicht aktualisiert")
    end
  end

  describe "in the PDF report" do
    it "prints one version" do
      html = printed
      expect(html.find(automatic)).to have_text(note).and have_no_text(review)
      expect(html).to have_no_css(approved)

      approve
      html = printed
      expect(html.find(approved)).to have_text("Schatten").and have_no_text(review)
      expect(html).to have_no_css(automatic)
    end

    it "prints the version that counts when an older choice names the other one" do
      approve
      choice = { phase_ids: [phase.id], sections: { phase.id.to_s => ["topic_clustering"] }}
      html = printed(pdf_options: choice)

      expect(html).to have_css(approved)
      expect(html).to have_no_css(automatic)
    end

    it "offers one section" do
      options_path = evaluation_pdf_options_adm_projekts_projekt_path(projekt)
      expect(page(options_path)).to have_field("Themen", checked: true, count: 1, exact: true)

      approve
      expect(page(options_path)).to have_field("Themen", checked: true, count: 1, exact: true)
    end
  end

  describe "on the projekt page" do
    let(:visibility) { phase.create_projekt_phase_evaluation_visibility!(themes_choice: "automatic") }

    before { visibility }

    it "keeps showing visitors the automatic themes after an approval, until somebody chooses the others" do
      logout
      expect(projekt_page).to have_css(automatic, text: "Zebrastreifen")

      approve
      html = projekt_page
      expect(html.find(automatic)).to have_text("Zebrastreifen").and have_no_text(note)
      expect(html).to have_no_css(approved)

      visibility.update!(themes_choice: "approved")
      html = projekt_page
      expect(html).to have_css(approved, text: "Schatten")
      expect(html).to have_no_css(automatic)
    end

    it "shows whoever edits the projekt one version with its switch as well" do
      approve
      html = projekt_page
      expect(html).to have_css("#{automatic} .footer-evaluation-section-toggle")
      expect(html).to have_no_css(approved)

      %w[approved none].each do |choice|
        visibility.update!(themes_choice: choice)
        html = projekt_page
        expect(html).to have_css("#{approved} .footer-evaluation-section-toggle")
        expect(html).to have_no_css(automatic)
      end
    end
  end
end
