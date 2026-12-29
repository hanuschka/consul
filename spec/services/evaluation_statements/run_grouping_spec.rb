require "rails_helper"

describe EvaluationStatements::Run, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:calls) { [] }
  let(:found) { ["Schatten"] }

  before do
    allow(EvaluationStatements).to receive_messages(enabled?: true, available?: true)
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << :read
      sources.each { read(it) }.any?
    end
    allow(EvaluationStatements::BuildThemes).to receive(:call) do |_phase, _statements, known:|
      calls << :build
      (found - known.map(&:title)).map { { title: it, summary: "Vorläufig." } }
    end
    allow(EvaluationStatements::AssignThemes).to receive(:call) do |_phase, themes, statements|
      calls << :assign
      place(statements, themes.first)
    end
    allow(EvaluationStatements::SummarizeTheme).to receive(:call) do |_phase, theme, _statements|
      calls << :summarize
      theme.update_columns(summary: "Neu.", summarized_at: Time.current)
    end
  end

  def read(source)
    text = EvaluationStatements::ContributionText.new(source.source)
    source.evaluation_statements.destroy_all
    source.evaluation_statements.create!(start_pos: 0, end_pos: 4, kind: :problem, label: text.text.first(80))
    source.update_columns(status: "done", text_digest: text.digest)
  end

  def place(statements, theme)
    statements.update_all(evaluation_theme_id: theme.id, assigned_at: Time.current)
    true
  end

  def proposals(*descriptions)
    descriptions.map { create(:proposal, projekt_phase: phase, admin_accepted: true, description: it) }
  end

  def run!(**)
    phase.update_columns(evaluation_statements_run: "run")
    EvaluationStatements::Run.call(phase, "run", **)
    phase.reload
  end

  it "groups what it has read, and sends nothing on a second run" do
    proposals("Eins", "Zwei")

    expect(run!).to be_evaluation_statements_completed
    expect(calls).to eq(%i[read build assign summarize])
    expect(EvaluationTheme.sole).to have_attributes(title: "Schatten", summary: "Neu.")
    expect(EvaluationStatement.distinct.pluck(:evaluation_theme_id)).to eq([EvaluationTheme.sole.id])

    calls.clear
    expect(run!).to be_evaluation_statements_completed
    expect(calls).to be_empty
  end

  it "groups statements that were found before there were themes without reading them again" do
    read_proposal(phase, "Schatten fehlt")

    run!

    expect(calls).to eq(%i[build assign summarize])
  end

  it "keeps a renamed theme, a moved and a dismissed statement with ten new contributions" do
    proposals("Eins", "Zwei", "Drei")
    run!
    renamed = EvaluationTheme.sole
    renamed.update!(title: "Bäume", summary: "Von Hand.", edited_at: Time.current)
    other = phase.evaluation_themes.create!(title: "Wege", origin: :manual)
    statement("Eins").update!(evaluation_theme: other, edited_at: Time.current)
    statement("Zwei").update!(dismissed_at: Time.current)
    before = EvaluationStatement.order(:id).map(&:attributes)
    themes = [renamed, other].map { it.reload.attributes }

    proposals(*Array.new(10) { "Neu #{it}" })
    run!

    expect(EvaluationStatement.order(:id).first(3).map(&:attributes)).to eq(before)
    expect([renamed, other].map { it.reload.attributes }).to eq(themes)
    expect(renamed.evaluation_statements.count).to eq(12)
  end

  it "does not rewrite the summary of an approved theme" do
    proposals("Eins")
    run!
    EvaluationTheme.sole.update!(summary: "Geprüft.", approved_at: Time.current)
    proposals("Zwei")

    expect(run!).to be_evaluation_statements_completed
    expect(EvaluationTheme.sole.summary).to eq("Geprüft.")
  end

  it "stays unfinished and keeps everything when no themes can be built" do
    proposals("Eins")
    run!
    stored = -> { [EvaluationTheme, EvaluationStatement].map { it.order(:id).map(&:attributes) } }
    before = stored.call
    allow(EvaluationStatements::BuildThemes).to receive(:call).and_return(nil)

    expect(run!(restart: true)).to be_evaluation_statements_failed
    expect(stored.call).to eq(before)
  end

  it "replaces the themes on a restart" do
    proposals("Eins")
    run!
    old = EvaluationTheme.sole.tap { it.update!(title: "Von Hand", edited_at: Time.current) }

    run!(restart: true)

    expect(EvaluationTheme.sole).to have_attributes(title: "Schatten")
    expect(EvaluationTheme.sole).not_to eq(old)
    expect(EvaluationStatement.sole.evaluation_theme).to eq(EvaluationTheme.sole)
  end

  it "withdraws approvals as soon as a restart begins, not on a normal run" do
    allow(EvaluationStatements::ExtractJob).to receive(:perform_later)
    theme = phase.evaluation_themes.create!(title: "Schatten", approved_at: Time.current)

    EvaluationStatements::Run.start(phase)
    expect(theme.reload).to be_approved

    phase.update_columns(evaluation_statements_status: "completed")
    EvaluationStatements::Run.start(phase, restart: true)
    expect(theme.reload).not_to be_approved
    expect(EvaluationStatements::ExtractJob).to have_received(:perform_later)
      .with(phase.id, kind_of(String), restart: true)
  end

  it "asks once more for a statement the model has skipped, then leaves it to the next run" do
    proposals("Eins", "Zwei")
    allow(EvaluationStatements::AssignThemes).to receive(:call) do |_phase, themes, statements|
      calls << statements.map(&:label)
      place(statements.where.not(label: "Zwei"), themes.first)
    end

    expect(run!).to be_evaluation_statements_failed
    expect(calls.grep(Array)).to eq([%w[Eins Zwei], %w[Zwei]])
  end

  it "assigns at most 100 statements at once" do
    read_proposal(phase, *Array.new(101) { "Aussage #{it}" })

    run!

    expect(calls.count(:assign)).to eq(2)
  end

  it "gives up after three failed calls in a row" do
    stub_const("#{EvaluationStatements::Run}::ASSIGN_BATCH_SIZE", 1)
    read_proposal(phase, *Array.new(5) { "Aussage #{it}" })
    allow(EvaluationStatements::AssignThemes).to receive(:call) { calls << :assign && false }

    expect(run!).to be_evaluation_statements_failed
    expect(calls).to eq(%i[build assign assign assign])
    expect(EvaluationTheme.count).to eq(1)
  end

  it "does not build the themes twice when the time is up in between" do
    proposals("Eins")
    allow(EvaluationStatements::BuildThemes).to receive(:call) do
      travel 9.minutes
      calls << :build
      [{ title: "Schatten", summary: nil }]
    end
    jobs = []
    allow(EvaluationStatements::ExtractJob).to receive(:perform_later) { |*args, **state| jobs << [args, state] }

    expect(run!(restart: true)).to be_evaluation_statements_processing
    expect(jobs).to eq([[[phase.id, "run", 0, true], { restart: true, themes_built: true }]])

    EvaluationStatements::ExtractJob.perform_now(*jobs.first.first, **jobs.first.last)
    expect(calls).to eq(%i[read build assign summarize])
    expect(phase.reload).to be_evaluation_statements_completed
  end

  it "removes an empty theme nobody has touched" do
    proposals("Eins")
    empty, kept = %w[Leer Eigenes].map { phase.evaluation_themes.create!(title: it) }
    kept.origin_manual!
    allow(EvaluationStatements::AssignThemes).to receive(:call) do |_phase, themes, statements|
      place(statements, themes.last)
    end

    run!

    expect(EvaluationTheme.where(id: [empty, kept])).to eq([kept])
  end

  it "groups nothing from a contribution that was withdrawn" do
    read_proposal(phase, "Schatten fehlt").update_columns(retired_at: Time.current)

    expect(run!).to be_evaluation_statements_completed
    expect(calls).to be_empty
  end
end
