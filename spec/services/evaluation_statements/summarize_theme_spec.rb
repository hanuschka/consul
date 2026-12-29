require "rails_helper"

describe EvaluationStatements::SummarizeTheme, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:prompts) { [] }
  let(:theme) { phase.evaluation_themes.create!(title: "Schatten", summary: "Bisher.") }

  before do
    read_proposal(phase, "Schatten fehlt", theme: theme,
                                           description: "Mehr Schatten am See wäre für alle schön.")
    allow(Rails.logger).to receive(:warn)
  end

  def summarize(text)
    prompts << stub_evaluation_model { { summary: text } }
    EvaluationStatements::SummarizeTheme.call(phase, theme, theme.evaluation_statements.kept)
  end

  it "writes the summary from the short versions" do
    expect(summarize("Es ist zu heiß. Gewünscht werden Bäume.")).to be(true)
    expect(theme.reload).to have_attributes(summary: "Es ist zu heiß. Gewünscht werden Bäume.",
                                            summary_digest: EvaluationStatements::SummarizeTheme.digest(["Schatten fehlt"]))
    expect(prompts.sole.sole).to eq("Thema: Schatten\nAussagen (JSON): [\"Schatten fehlt\"]")
    expect(AiUsageRecord::FEATURES).to include(described_class::FEATURE)
  end

  it "keeps the old one when the new one copies a citizen, and does not ask again" do
    expect(summarize("Mehr Schatten am See wäre für alle schön.")).to be(true)
    expect(theme.reload).to have_attributes(summary: "Bisher.", summary_digest: be_present)
  end

  it "does not touch a theme that was edited or approved" do
    theme.update!(edited_at: Time.current)

    summarize("Es ist zu heiß.")

    expect(theme.reload.summary).to eq("Bisher.")
  end

  it "fails on an empty answer" do
    expect(summarize("")).to be(false)
    expect(theme.reload.summary_digest).to be_nil
  end
end
