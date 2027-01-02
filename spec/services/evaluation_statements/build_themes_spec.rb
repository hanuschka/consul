require "rails_helper"

describe EvaluationStatements::BuildThemes, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:answer) { [theme("Schatten"), theme("Wege")] }
  let!(:prompts) { stub_evaluation_model { { themes: answer } } }

  before do
    read_proposal(phase, "Schatten fehlt", "Bäume fehlen")
    allow(Rails.logger).to receive(:warn)
  end

  def theme(title, description = "Alles dazu.")
    { title: title, description: description }
  end

  def build(known: [])
    EvaluationStatements::BuildThemes.call(phase, EvaluationStatement.all, known: known)
  end

  it "returns the themes and stores nothing" do
    expect(build).to eq(["Schatten", "Wege"].map { { title: it, summary: "Alles dazu." } })
    expect(EvaluationTheme.count).to eq(0)
    expect(AiUsageRecord::FEATURES).to include(described_class::FEATURE)
  end

  it "sends the short versions, not what citizens wrote" do
    build

    expect(prompts.sole).to include('["Schatten fehlt","Bäume fehlen"]', "Höchstens 12 neue Themen")
    expect(prompts.sole).not_to include("Mehr Schatten am See")
  end

  it "sends the existing themes and never returns them again" do
    known = [phase.evaluation_themes.create!(title: "Schatten", summary: "Hitze")]
    answer << theme("schatten") << theme("Wege")

    expect(build(known: known).map { it[:title] }).to eq(["Wege"])
    expect(prompts.sole).to include('[{"title":"Schatten","description":"Hitze"}]',
                                    "Höchstens 11 neue Themen")
  end

  it "is fine with no new theme only when there are some" do
    answer.clear

    expect(build(known: [phase.evaluation_themes.create!(title: "Schatten")])).to eq([])
    expect(build).to be_nil
  end

  it "makes no call when there is no room for another theme" do
    known = Array.new(12) { phase.evaluation_themes.create!(title: "Thema #{it}") }

    expect(build(known: known)).to eq([])
    expect(prompts).to be_empty
  end

  it "keeps at most twelve and leaves out what copies a citizen" do
    letters = ("A".."Z").to_a
    answer.replace([theme("Mehr Schatten am See wäre für alle schön"), *letters.map { theme("Thema #{it}") }])
    read_proposal(phase, "Kurz", description: "Mehr Schatten am See wäre für alle schön.")

    expect(build.map { it[:title] }).to eq(letters.first(12).map { "Thema #{it}" })
  end

  it "merges the themes of several calls" do
    stub_const("#{EvaluationStatements::BuildThemes}::CHUNK", 1)

    expect(build.size).to eq(2)
    expect(prompts.size).to eq(3)
    expect(prompts.last).to include("Vorschläge (JSON)")
  end

  it "answers nil when a call fails and logs no text" do
    stub_evaluation_model { raise "Schatten fehlt" }

    expect(build).to be_nil
    expect(Rails.logger).to have_received(:warn).with(/evaluation_statements.themes failed: RuntimeError\z/)
  end
end
