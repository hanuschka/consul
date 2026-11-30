require "rails_helper"

# The themes and tone of a Mitmachbox phase's free texts (stored under
# open_answer_themes, see ProjektEvaluations::GeneratePhaseEvaluation) in the
# KI tab of the admin page and in the admin PDF. Never in the public footer.
describe "adm/projekts/projekts/evaluation/_mitmachbox_phase_section (open answer themes)", type: :view do
  let(:partial) { "adm/projekts/projekts/evaluation/mitmachbox_phase_section" }
  let(:record) { create(:mitmachbox_phase) }
  let(:switch_key) { "feature.mitmachbox.ai_open_answers" }
  let(:themes) do
    {
      "generated_at" => "2026-11-30T10:00:00+01:00",
      "tone" => "Sachlich kritisch",
      "questions" => [
        { "question_id" => 7311, "prompt" => "Was fehlt hier?", "total" => 42, "analysed" => 40, "skipped" => nil,
          "themes" => [
            { "title" => "Mehr Sitzplätze", "summary" => "Viele wünschen Bänke im Schatten.", "count" => 18 },
            { "title" => "Sauberkeit 24 Stunden", "summary" => "Der Platz wirkt ungepflegt.", "count" => 9,
              "unverified" => true }
          ] },
        { "question_id" => 7312, "prompt" => "Noch etwas?", "total" => 6, "analysed" => 0, "skipped" => "too_few",
          "themes" => [] }
      ]
    }
  end
  let(:stats) do
    { "linked" => true, "published" => true, "responses_total" => 40, "open_text_count" => 48,
      "results" => { "questions" => [] }, "report" => {} }
  end
  let(:data) do
    { "phase_id" => record.id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
      "stats" => stats, "open_answer_themes" => themes }
  end
  let(:ai_available) { true }
  let(:switch_on) { true }

  before do
    allow(Ai::Settings).to receive(:ai_available?).and_return(ai_available)
    record.settings.find_by(key: switch_key).update!(value: "active") if switch_on
  end

  around { |example| I18n.with_locale(:de, &example) }

  def render_section(phase = data, **locals)
    render partial: partial, locals: { phase: phase, accent_color: "#0E7490", accent_light_color: "#CFFAFE",
                                       accent_shades: ["#0E7490"], only_tab: "ai",
                                       hidden_sections: %w[ai_questions], admin_tools: true }.merge(locals)
    Capybara.string(rendered)
  end

  let(:block) { "section[data-section='open_answer_themes']" }

  it "shows per question the prompt, the base line, theme cards with title, summary and count, and the tone pill" do
    page = render_section(tabbed: true)

    expect(page).to have_css("custom-tab-panel[for='ai'] > #{block}[data-pdf-chunk='phase:#{record.id}:open_answer_themes']")
    expect(page.find("#{block} .er-section-title")).to have_text "Themen aus eigenen Antworten"
    expect(page).to have_css("#{block} h4", text: "Was fehlt hier?")
    expect(page).to have_text "40 von 42 eigenen Antworten ausgewertet"
    expect(page).to have_css("#{block} .insight-card", count: 2)

    card = page.find("#{block} .insight-card", text: "Mehr Sitzplätze")
    expect(card).to have_css(".insight-title", text: "Mehr Sitzplätze")
    expect(card).to have_css(".insight-body", text: "Viele wünschen Bänke im Schatten.")
    expect(card).to have_text "18 Antworten"
    expect(card).not_to have_css(".evaluation-ai-unverified")

    pill = page.find("#{block} .phase-tone-pill")
    expect(pill).to have_css(".phase-tone-pill__label", text: "Tonalität der eigenen Antworten")
    expect(pill).to have_css(".phase-tone-pill__value", text: "Sachlich kritisch")
  end

  it "uses the singular for a theme with one answer and groups large counts" do
    one = themes.deep_dup
    one["questions"][0]["themes"][0]["count"] = 1
    one["questions"][0]["themes"][1]["count"] = 1200
    page = render_section(data.merge("open_answer_themes" => one))

    expect(page.find("#{block} .insight-card", text: "Mehr Sitzplätze")).to have_css(".insight-label", exact_text: "1 Antwort")
    expect(page.find("#{block} .insight-card", text: "Sauberkeit")).to have_css(".insight-label", exact_text: "1.200 Antworten")
  end

  it "shows no tone pill without a tone" do
    page = render_section(data.merge("open_answer_themes" => themes.merge("tone" => nil)))

    expect(page).to have_css("#{block} .insight-card")
    expect(page).not_to have_css(".phase-tone-pill")
  end

  it "shows the flag line under an unverified theme only" do
    page = render_section

    flagged = page.find("#{block} .insight-card", text: "Sauberkeit 24 Stunden")
    expect(flagged).to have_css(".evaluation-ai-unverified", text: "Zahl nicht belegt, bitte prüfen.")
    expect(page).to have_css("#{block} .evaluation-ai-unverified", count: 1)
  end

  it "shows the too_few line for a skipped question" do
    page = render_section

    expect(page).to have_css("#{block} h4", text: "Noch etwas?")
    expect(page).to have_text "Zu wenige eigene Antworten für Themen (mindestens 10)."
    expect(page).not_to have_text "0 von 6"
  end

  it "reads symbol keys as well as string keys" do
    page = render_section(data.merge("open_answer_themes" => themes.deep_symbolize_keys))

    expect(page).to have_css("#{block} .insight-title", text: "Mehr Sitzplätze")
  end

  it "puts the themes after the key findings" do
    finding = { "label" => "Zustimmung", "title" => "Hohe Zustimmung", "body" => "30 von 40", "sentiment" => "positive",
                "references" => [] }

    page = render_section(data.merge("key_findings" => [finding]))

    expect(page.all("section[data-section]").map { |node| node["data-section"] }).to eq %w[key_findings open_answer_themes]
  end

  it "escapes a title and a summary containing markup" do
    evil = themes.deep_dup
    evil["questions"][0]["themes"][0]["title"] = "<script>alert(1)</script><b>Fett</b>"
    evil["questions"][0]["themes"][0]["summary"] = "<img src=x onerror=alert(2)>"

    page = render_section(data.merge("open_answer_themes" => evil))

    expect(page).not_to have_css("#{block} script, #{block} b, #{block} img")
    expect(rendered).to include("&lt;script&gt;alert(1)&lt;/script&gt;&lt;b&gt;Fett&lt;/b&gt;")
    expect(rendered).to include("&lt;img src=x onerror=alert(2)&gt;")
  end

  it "puts no theme content and no question id into a DOM id or data attribute" do
    page = render_section

    attributes = page.all("#{block}, #{block} *").flat_map do |node|
      node.native.attributes.values.select { |attr| attr.name == "id" || attr.name.start_with?("data-") }
    end

    expect(attributes.map(&:value).join(" ")).not_to match(/Sitz|Sauber|Wünschen|Was fehlt|Noch etwas|7311|7312/)
  end

  context "when the switch is off" do
    let(:switch_on) { false }

    it "shows only the disabled hint and hides the stored themes and tone" do
      page = render_section(tabbed: true)

      expect(page).to have_css("custom-tab-panel[for='ai'] #{block}", text: "Die Auswertung der Freitexte ist für diese Phase ausgeschaltet.")
      expect(page).to have_text "Sie lässt sich in der Phasenübersicht einschalten."
      expect(page).not_to have_text "Mehr Sitzplätze"
      expect(page).not_to have_css(".insight-card, .phase-tone-pill")
      expect(rendered).not_to include("Sachlich kritisch")
    end

    it "shows no hint outside the admin page" do
      page = render_section(admin_tools: false)

      expect(page).not_to have_css(block)
    end

    it "shows no hint in the PDF" do
      page = render_section(pdf_mode: true, only_tab: nil)

      expect(page).not_to have_css(block)
    end
  end

  context "when AI is not available" do
    let(:ai_available) { false }

    it "renders nothing new, not even with the switch stored on" do
      page = render_section

      expect(page).not_to have_css(block)
      expect(rendered).not_to include("Mehr Sitzplätze")
      expect(rendered).not_to include("ausgeschaltet")
    end
  end

  context "when the switch is on but nothing is stored yet" do
    let(:empty_note) { "Noch keine Themen. Sie entstehen beim nächsten Klick auf „KI-Analyse neu generieren“." }

    it "shows only the empty-state line, no headline, theme or tone" do
      [data.except("open_answer_themes"),
       data.merge("open_answer_themes" => { "questions" => [] }),
       data.merge("open_answer_themes" => { "tone" => nil, "questions" => [] })].each do |phase|
        page = render_section(phase)

        expect(page).to have_css("#{block} .phase-empty-note", text: empty_note)
        expect(page).not_to have_css("#{block} .er-section-title, #{block} h4, .insight-card, .phase-tone-pill")
      end
    end

    it "renders nothing outside the admin page and in the PDF" do
      expect(render_section(data.except("open_answer_themes"), admin_tools: false)).not_to have_css(block)
      expect(render_section(data.except("open_answer_themes"), pdf_mode: true, only_tab: nil)).not_to have_css(block)
    end

    it "shows the tone and the too_few lines when every question was skipped" do
      skipped = themes.merge("questions" => [themes["questions"].last,
                                              themes["questions"].last.merge("prompt" => "Und sonst?")])

      page = render_section(data.merge("open_answer_themes" => skipped))

      expect(page.find("#{block} .phase-tone-pill__value")).to have_text "Sachlich kritisch"
      expect(page).to have_css("#{block} h4", text: "Noch etwas?")
      expect(page).to have_css("#{block} h4", text: "Und sonst?")
      expect(page).to have_text("Zu wenige eigene Antworten für Themen (mindestens 10).", count: 2)
      expect(page).not_to have_css("#{block} .insight-card")
    end

    it "shows the too_few lines of skipped questions without a tone" do
      skipped = themes.merge("tone" => nil, "questions" => [themes["questions"].last])

      page = render_section(data.merge("open_answer_themes" => skipped))

      expect(page).to have_text "Zu wenige eigene Antworten für Themen (mindestens 10)."
      expect(page).not_to have_css(".phase-tone-pill")
    end
  end

  describe "in the PDF" do
    let(:selection) do
      PdfServices::EvaluationPdfSelection.new(
        phase_ids: [record.id], sections_by_phase: { record.id => %w[open_answer_themes] }
      )
    end

    it "carries a PDF chunk when the selection includes the section" do
      page = render_section(pdf_mode: true, selection: selection, only_tab: nil)

      expect(page.all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }).to eq ["phase:#{record.id}:open_answer_themes"]
      expect(page).to have_css("#{block} .insight-card", count: 2)
      expect(page).to have_css("#{block} .phase-tone-pill")
    end

    it "renders the tone and the too_few lines like the tab when every question was skipped" do
      skipped = themes.merge("questions" => [themes["questions"].last])

      page = render_section(data.merge("open_answer_themes" => skipped), pdf_mode: true, selection: selection, only_tab: nil)

      expect(page.all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }).to eq ["phase:#{record.id}:open_answer_themes"]
      expect(page.find("#{block} .phase-tone-pill__value")).to have_text "Sachlich kritisch"
      expect(page).to have_text "Zu wenige eigene Antworten für Themen (mindestens 10)."
    end

    it "leaves the section out when only too_few lines would be left" do
      skipped = themes.merge("tone" => nil, "questions" => [themes["questions"].last])

      page = render_section(data.merge("open_answer_themes" => skipped), pdf_mode: true, selection: selection, only_tab: nil)

      expect(page).not_to have_css(block)
    end

    it "leaves the section out when the selection does not include it" do
      other = PdfServices::EvaluationPdfSelection.new(
        phase_ids: [record.id], sections_by_phase: { record.id => %w[kpis] }
      )

      expect(render_section(pdf_mode: true, selection: other, only_tab: nil)).not_to have_css(block)
    end
  end

  describe "never public" do
    it "shows neither themes nor tone in the public footer, on either tab" do
      %w[stats ai].each do |tab|
        page = render_section(admin_tools: false, only_tab: tab,
                              hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS,
                              selection: PdfServices::EvaluationPdfSelection.new(
                                phase_ids: [record.id],
                                sections_by_phase: { record.id => PdfServices::EvaluationPdfSelection.available_sections("ProjektPhase::MitmachboxPhase", phase: record) }
                              ))

        expect(page).not_to have_css(block)
        expect(page).not_to have_css(".phase-tone-pill")
      end
      expect(rendered).not_to include("Mehr Sitzplätze")
      expect(rendered).not_to include("Sachlich kritisch")
    end
  end
end
