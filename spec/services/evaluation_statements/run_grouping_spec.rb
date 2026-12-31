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
    allow(EvaluationStatements::SummarizeTheme).to receive(:call) do |_phase, theme, statements|
      calls << :summarize
      digest = EvaluationStatements::SummarizeTheme.digest(statements.order(:id).pluck(:label))
      theme.update_columns(summary: "Neu.", summary_digest: digest)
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

  def run!(restart: false)
    phase.update_columns(evaluation_statements_run: "run", evaluation_statements_status: "processing",
                         evaluation_statements_active_at: Time.current, evaluation_statements_restart: restart)
    EvaluationStatements::Run.call(phase, "run")
    phase.reload
  end

  # What a click does, up to the end of the run.
  def click!(restart: false)
    EvaluationStatements::Run.start(phase, restart: restart)
    phase.reload
  end

  def fail_reading
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << :read
      sources.each { it.update_columns(status: "failed") }
      false
    end
  end

  def stored
    [EvaluationTheme, EvaluationStatement].map { it.order(:id).map(&:attributes) }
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
    before = stored
    allow(EvaluationStatements::BuildThemes).to receive(:call).and_return(nil)

    expect(run!(restart: true)).to be_evaluation_statements_failed
    expect(stored).to eq(before)
  end

  it "goes on with the old themes when a restart has read everything but built no themes" do
    proposals("Eins", "Zwei")
    run!
    old = EvaluationTheme.sole
    old.update!(title: "Bäume", response: "Wir pflanzen.", edited_at: Time.current)
    allow(EvaluationStatements::BuildThemes).to receive(:call).and_return(nil)

    expect(click!(restart: true)).to be_evaluation_statements_failed
    expect(old.reload).to have_attributes(title: "Bäume", response: "Wir pflanzen.")
    expect(EvaluationStatement.ungrouped.count).to eq(2)

    allow(EvaluationStatements::BuildThemes).to receive(:call).and_return([])
    calls.clear

    expect(click!).to be_evaluation_statements_completed
    expect(calls).to eq(%i[assign])
    expect(EvaluationStatement.distinct.pluck(:evaluation_theme_id)).to eq([old.id])
  end

  [1, 16].each do |count|
    it "keeps everything when a restart can read none of #{count} contributions" do
      proposals(*Array.new(count) { "Beitrag #{it}" })
      run!
      EvaluationTheme.sole.update!(response: "Wir pflanzen im Herbst.", edited_at: Time.current)
      before = stored
      fail_reading

      expect(click!(restart: true)).to be_evaluation_statements_failed
      expect(stored).to eq(before)
      expect(phase.evaluation_sources).to all(be_done)
    end
  end

  it "keeps what was corrected after a restart that failed or died" do
    proposals("Eins", "Zwei")
    run!
    fail_reading
    click!(restart: true)
    statement("Eins").update!(dismissed_at: Time.current)
    kept = -> { [EvaluationTheme.pluck(:id, :title), EvaluationStatement.order(:id).map(&:attributes)] }
    before = kept.call

    expect(click!).to be_evaluation_statements_completed
    expect(kept.call).to eq(before)

    phase.evaluation_sources.update_all(status: "pending")
    phase.update_columns(evaluation_statements_status: "processing", evaluation_statements_restart: true,
                         evaluation_statements_active_at: 31.minutes.ago)

    expect(click!).to be_evaluation_statements_completed
    expect(kept.call).to eq(before)
  end

  it "does not read a failed contribution again once somebody has corrected its statements" do
    proposals("Eins", "Zwei")
    run!
    phase.evaluation_sources.update_all(status: "failed")
    kept = statement("Eins").tap { it.update!(edited_at: Time.current) }
    replaced = statement("Zwei")

    click!

    expect(EvaluationStatement.where(id: [kept, replaced])).to eq([kept])
    expect(phase.evaluation_sources).to all(be_done)
  end

  it "replaces the themes only once when its job is stopped afterwards and comes back" do
    proposals("Eins")
    run!
    allow(EvaluationStatements::AssignThemes).to receive(:call).and_raise(SignalException, "TERM")
    expect { run!(restart: true) }.to raise_error(SignalException)
    theme = EvaluationTheme.sole
    allow(EvaluationStatements::AssignThemes).to receive(:call) { |_phase, themes, all| place(all, themes.first) }

    EvaluationStatements::ExtractJob.perform_now(phase.id, "run")

    expect(phase.reload).to be_evaluation_statements_completed
    expect(EvaluationTheme.sole).to eq(theme)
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
      .with(phase.id, kind_of(String)).twice
  end

  describe "with a statement the AI left without a theme" do
    before do
      proposals("Eins", "Zwei", "Drei")
      allow(EvaluationStatements::AssignThemes).to receive(:call) do |_phase, themes, statements|
        calls << statements.map(&:label)
        statements.where(label: left_out).update_all(assigned_at: Time.current)
        place(statements.where.not(label: left_out), themes.first)
      end
      run!
      calls.clear
    end

    let(:left_out) { ["Eins", "Zwei"] }

    it "gives it another chance with new contributions" do
      left_out.clear
      proposals("Neu")

      expect(run!).to be_evaluation_statements_completed
      expect(calls.grep(Array).flatten).to match_array(%w[Eins Zwei Neu])
      expect(statement("Eins").evaluation_theme).to eq(EvaluationTheme.sole)
    end

    it "leaves it alone without new contributions" do
      left_out.clear

      expect(run!).to be_evaluation_statements_completed
      expect(calls).to be_empty
    end

    it "leaves it alone when somebody has decided so" do
      left_out.clear
      statement("Eins").update!(edited_at: Time.current)
      statement("Zwei").update!(dismissed_at: Time.current)
      proposals("Neu")
      run!

      expect(calls.grep(Array)).to eq([%w[Neu]])
      expect(statement("Eins").evaluation_theme).to be_nil
    end

    it "builds new themes from new statements only, so that a deleted theme does not come back" do
      EvaluationTheme.sole.destroy!
      proposals("Neu")
      labels = []
      allow(EvaluationStatements::BuildThemes).to receive(:call) do |_phase, statements, **|
        labels.concat(statements.map(&:label))
        [{ title: "Neues Thema" }]
      end
      run!

      expect(labels).to eq(["Neu"])
    end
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
    expect(jobs).to eq([[[phase.id, "run", 0, true], { themes_built: true }]])

    EvaluationStatements::ExtractJob.perform_now(*jobs.first.first, **jobs.first.last)
    expect(calls).to eq(%i[read build assign summarize])
    expect(phase.reload).to be_evaluation_statements_completed
  end

  it "removes an empty theme nobody has touched or answered" do
    proposals("Eins")
    empty, manual, answered = %w[Leer Eigenes Beantwortet].map { phase.evaluation_themes.create!(title: it) }
    manual.origin_manual!
    answered.update!(response: "Wir kümmern uns.")
    allow(EvaluationStatements::AssignThemes).to receive(:call) do |_phase, themes, statements|
      place(statements, themes.last)
    end

    run!

    expect(EvaluationTheme.where(id: [empty, manual, answered])).to contain_exactly(manual, answered)
  end

  it "removes a theme whose contributions were all hidden, and groups them again once they are back" do
    hidden, = proposals("Eins")
    run!
    hidden.hide

    expect(run!).to be_evaluation_statements_completed
    expect(EvaluationTheme.count).to eq(0)

    hidden.restore
    run!
    expect(statement("Eins").evaluation_theme).to eq(EvaluationTheme.sole)
  end

  it "keeps a theme whose statements were all dismissed by hand" do
    proposals("Eins")
    run!
    statement("Eins").update!(dismissed_at: Time.current)

    expect { run! }.not_to change { EvaluationTheme.ids }
  end

  it "writes the summary again when a statement is gone, moved or dismissed" do
    proposals("Eins", "Zwei", "Drei", "Vier")
    run!
    other = phase.evaluation_themes.create!(title: "Wege", origin: :manual)

    [
      -> { statement("Eins").evaluation_source.source.hide },
      -> { statement("Zwei").update!(evaluation_theme: other, edited_at: Time.current) },
      -> { statement("Drei").update!(dismissed_at: Time.current) }
    ].each do |change|
      change.call
      calls.clear
      run!
      expect(calls).to eq(%i[summarize])
    end

    calls.clear
    run!
    expect(calls).to be_empty
  end

  it "groups nothing from a contribution that was withdrawn" do
    read_proposal(phase, "Schatten fehlt").update_columns(retired_at: Time.current)

    expect(run!).to be_evaluation_statements_completed
    expect(calls).to be_empty
  end
end
