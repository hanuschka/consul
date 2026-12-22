require "rails_helper"

# The flag line "Zahl nicht belegt, bitte prüfen." under an AI text whose
# numbers the number check could not back (see Mitmachbox AI findings and
# summary): under a finding, under a section of the report summary and under
# the teaser of the phase card on the overview.
describe "AI flags of a Mitmachbox phase", type: :view do
  let(:flag) { "Zahl nicht belegt, bitte prüfen." }
  let(:projekt) { create(:projekt) }
  let(:phase_record) { create(:mitmachbox_phase, projekt: projekt) }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current) }
  let(:unverified) { { "unverified" => true } }

  let(:flagged_finding) do
    { "label" => "Zustimmung", "title" => "Hohe Zustimmung", "body" => "98 von 122 finden den Platz gut.",
      "sentiment" => "positive", "references" => [] }.merge(unverified)
  end
  let(:plain_finding) do
    { "label" => "Ort", "title" => "Rathaus vorn", "body" => "30 Antworten kamen am Rathaus.", "sentiment" => "primary",
      "references" => [] }
  end
  let(:short_summary) do
    [{ "heading" => "Beteiligung", "body" => "40 Antworten in 3 Tagen." }.merge(unverified),
     { "heading" => "Orte", "body" => "Am Rathaus kamen 30." }]
  end
  let(:data) do
    { "phase_id" => phase_record.id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
      "stats" => { "linked" => true, "responses_total" => 40 },
      "key_findings" => [flagged_finding, plain_finding], "short_summary" => short_summary }
  end

  around { |example| I18n.with_locale(:de, &example) }

  before do
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase_record, status: :completed, generated_at: Time.current, data: data
    )
  end

  def render_findings(phase_data = data)
    render partial: "adm/projekts/projekts/evaluation/phase_key_findings",
           locals: { phase: phase_data, accent: "#0E7490", accent_light: "#CFFAFE" }
    Capybara.string(rendered)
  end

  def render_summary
    render partial: "adm/projekts/projekts/evaluation/report_summary_section",
           locals: { evaluation: evaluation.reload, projekt: projekt, phase_palette: view.evaluation_phase_palette }
    Capybara.string(rendered)
  end

  def render_cards
    render partial: "adm/projekts/projekts/evaluation/phase_cards", locals: { evaluation: evaluation.reload, projekt: projekt }
    Capybara.string(rendered)
  end

  it "shows ‚Zahl nicht belegt, bitte prüfen.‘ under a flagged finding, a flagged summary section and the phase-card teaser" do
    findings = render_findings

    expect(findings.find(".insight-card", text: "Hohe Zustimmung")).to have_css(".insight-body + p.evaluation-ai-unverified", text: flag)
    expect(findings.find(".insight-card", text: "Rathaus vorn")).not_to have_css(".evaluation-ai-unverified")

    body = render_summary.find(".report-summary--phase-body")

    expect(body.all("p").map { |node| node.text.strip }).to eq(["40 Antworten in 3 Tagen.", flag, "Am Rathaus kamen 30."])
    expect(body).to have_css("p.evaluation-ai-unverified", count: 1)

    card = render_cards.find("#phase-#{phase_record.id}")

    expect(card).to have_css(".adm-evaluation-row__summary", text: "40 Antworten in 3 Tagen. Am Rathaus kamen 30.")
    expect(card).to have_css(".adm-evaluation-row__summary + p.evaluation-ai-unverified", text: flag)
  end

  context "without a flag" do
    let(:unverified) { {} }

    it "shows no flag for an unflagged one" do
      findings = render_findings
      summary = render_summary
      cards = render_cards

      expect(findings).to have_css(".insight-card", count: 2)
      expect(summary).to have_css(".report-summary--phase-body")
      expect(cards).to have_css("#phase-#{phase_record.id} p.adm-evaluation-row__summary")

      [findings, summary, cards].each do |part|
        expect(part).not_to have_css(".evaluation-ai-unverified")
        expect(part).not_to have_text flag
      end
    end
  end

  it "keeps the finding body to strong and em" do
    body = "<strong>98</strong> von <em>122</em><script>alert(1)</script><a href='https://example.org'>Link</a>" \
           "<img src=x onerror=alert(2)><h2>Titel</h2>"

    html = render_findings(data.merge("key_findings" => [flagged_finding.merge("body" => body)]))
           .find(".insight-body").native.inner_html

    expect(html).to include("<strong>98</strong>", "<em>122</em>")
    expect(html).not_to include("<script", "<a ", "<img", "<h2")
  end
end
