require "rails_helper"

describe EvaluationStatements::Run do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:calls) { [] }

  before do
    allow(EvaluationStatements).to receive_messages(enabled?: true, available?: true)
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << sources.map { it.source.description }
      sources.each { finish_reading(it) }
      true
    end
  end

  def proposals(*descriptions)
    descriptions.map { create(:proposal, projekt_phase: phase, admin_accepted: true, description: it) }
  end

  def run!
    claim!
    EvaluationStatements::Run.call(phase, "run")
  end

  def claim!(run = "run", **)
    phase.update_columns(evaluation_statements_run: run, evaluation_statements_status: "processing",
                         evaluation_statements_active_at: Time.current, **)
  end

  # Runs every job that a run hands over to, and returns how many there were.
  def run_to_the_end!(limit: 10)
    jobs = [["run", {}]]
    claim!
    allow(EvaluationStatements::ExtractJob).to receive(:perform_later) do |_id, run, failures, success, **state|
      jobs << [run, { failures: failures, any_success: success, **state }]
    end

    count = 0
    while (run, state = jobs.shift) && (count += 1) <= limit
      EvaluationStatements::Run.call(phase, run, **state)
    end
    count
  end

  def finish_reading(source)
    source.update_columns(status: "done", text_digest: EvaluationStatements::ContributionText.new(source.source).digest)
  end

  def fail_reading(sources)
    sources.each { it.update_columns(status: "failed") }
    false
  end

  describe ".start" do
    before { allow(EvaluationStatements::ExtractJob).to receive(:perform_later) }

    it "starts one run, not two" do
      expect(EvaluationStatements::Run.start(phase)).to be(true)
      expect(EvaluationStatements::Run.start(ProjektPhase.find(phase.id))).to be(false)
      expect(EvaluationStatements::ExtractJob).to have_received(:perform_later).once
        .with(phase.id, kind_of(String))
      expect(EvaluationStatements::Run).to be_running(phase.reload)
    end

    it "takes over a run that has not moved for half an hour" do
      EvaluationStatements::Run.start(phase)
      phase.update_columns(evaluation_statements_active_at: 31.minutes.ago)

      expect(EvaluationStatements::Run).not_to be_running(phase.reload)
      expect(EvaluationStatements::Run.start(phase)).to be(true)
    end

    it "does nothing while the evaluation is off or the phase has no contributions of its own" do
      expect(EvaluationStatements::Run.start(create(:voting_phase))).to be(false)
      allow(EvaluationStatements).to receive(:available?).and_return(false)

      expect(EvaluationStatements::Run.start(phase)).to be(false)
      expect(phase.reload.evaluation_statements_status).to be_nil
      expect(EvaluationStatements::ExtractJob).not_to have_received(:perform_later)
    end

    it "queues failed contributions again, and all of them on a restart" do
      done, failed = proposals("Eins", "Zwei").map { phase.evaluation_sources.create!(source: it) }
      done.done!
      failed.failed!

      EvaluationStatements::Run.start(phase)
      expect([done, failed].map { it.reload.status }).to eq(%w[done pending])

      phase.update_columns(evaluation_statements_status: "completed")
      EvaluationStatements::Run.start(phase, restart: true)
      expect(done.reload).to be_pending
    end
  end

  it "reads everything once and nothing on a second run" do
    proposals("Eins", "Zwei")

    run!
    run!

    expect(calls).to eq([%w[Eins Zwei]])
    expect(phase.reload).to be_evaluation_statements_completed
    expect(phase.evaluation_statements_finished_at).to be_present
  end

  it "sends at most 15 contributions and a limited number of characters at once" do
    stub_const("#{EvaluationStatements::Run}::BATCH_CHARACTERS", 300)
    proposals(*Array.new(16) { "Nummer #{it}" })
    proposals("a" * 200, "b" * 200)

    run!

    expect(calls.map(&:size)).to eq([15, 2, 1])
  end

  it "goes on with what is open after a run was cut off" do
    proposals(*Array.new(16) { "Nummer #{it}" })
    allow(EvaluationStatements::ExtractBatch).to receive(:call).and_wrap_original do |_, _phase, sources|
      raise SignalException, "TERM" if calls.any?

      calls << sources.size
      sources.each { finish_reading(it) }
      true
    end
    expect { run! }.to raise_error(SignalException)
    expect(phase.reload).to be_evaluation_statements_processing

    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << sources.size
      true
    end
    run!

    expect(calls).to eq([15, 1])
  end

  it "hands the rest to a new job when the time is up" do
    proposals("Eins")
    stub_const("#{EvaluationStatements::Run}::TIME_BUDGET", -1.second)
    allow(EvaluationStatements::ExtractJob).to receive(:perform_later)

    run!

    expect(calls).to be_empty
    expect(EvaluationStatements::ExtractJob).to have_received(:perform_later)
      .with(phase.id, "run", 0, false, themes_built: false)
    expect(phase.reload).to be_evaluation_statements_processing
  end

  it "gives up after three failed calls in a row" do
    proposals(*Array.new(61) { "Nummer #{it}" })
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << sources.size
      fail_reading(sources)
    end

    run!

    expect(calls.size).to eq(3)
    expect(phase.reload).to be_evaluation_statements_failed
  end

  describe "with a provider that hangs until the time of the job is up" do
    before do
      stub_const("#{EvaluationStatements::Run}::BATCH_SIZE", 1)
      allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
        calls << sources.map { it.source.description }
        travel 9.minutes
        hanging?(sources) ? fail_reading(sources) : sources.each { finish_reading(it) }.any?
      end
    end

    def hanging?(_sources) = true

    it "gives up after three jobs instead of asking for the same contribution again and again" do
      proposals("Eins", "Zwei", "Drei", "Vier")

      expect(run_to_the_end!).to eq(3)
      expect(calls).to eq([%w[Eins], %w[Zwei], %w[Drei]])
      expect(phase.reload).to be_evaluation_statements_failed
    end

    it "gets past a single contribution that always hangs" do
      proposals("Eins", "Zwei", "Drei")
      allow(self).to receive(:hanging?) { |sources| sources.first.source.description == "Eins" }

      run_to_the_end!

      expect(calls).to eq([%w[Eins], %w[Zwei], %w[Drei]])
      expect(phase.reload).to be_evaluation_statements_completed
      expect(phase.evaluation_sources.order(:id).map(&:status)).to eq(%w[failed done done])
    end
  end

  it "never sends a contribution that was withdrawn after it had been read" do
    kept, retired, unpublished, moved = proposals("Bleibt", "Zurück", "Entwurf", "Umgezogen")
    run!
    calls.clear
    retired.update_columns(retired_at: Time.current)
    unpublished.update_columns(published_at: nil)
    moved.update_columns(projekt_phase_id: create(:proposal_phase).id)
    phase.evaluation_sources.update_all(status: "pending")

    run!

    expect(calls).to eq([[kept.description]])
  end

  it "sends nothing that was hidden, withdrawn or edited while an earlier call was running" do
    stub_const("#{EvaluationStatements::Run}::BATCH_CHARACTERS", 1)
    _first, hidden, retired, edited = proposals("Eins", "Verborgen", "Zurück", "Alter Text")
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << sources.map { it.source.description }
      hidden.update_columns(hidden_at: Time.current)
      retired.update_columns(retired_at: Time.current)
      edited.update!(description: "Neuer Text")
      sources.each { finish_reading(it) }
      true
    end

    run!

    expect(calls).to eq([%w[Eins], ["Neuer Text"]])
    expect(phase.reload).to be_evaluation_statements_completed
  end

  it "stops when a newer run has taken over" do
    proposals("Eins")
    claim!("newer")

    EvaluationStatements::Run.call(phase, "older")

    expect(calls).to be_empty
    expect(phase.reload).to be_evaluation_statements_processing
  end

  it "does not come back to life after it was finished or given up as dead" do
    proposals("Eins")

    claim!(evaluation_statements_active_at: 31.minutes.ago)
    EvaluationStatements::Run.call(phase, "run")
    expect(phase.reload.evaluation_statements_active_at).to be < 30.minutes.ago

    claim!(evaluation_statements_status: "failed")
    EvaluationStatements::Run.call(phase, "run")
    expect(phase.reload).to be_evaluation_statements_failed
    expect(calls).to be_empty
  end

  it "is completed when only a part failed" do
    proposals(*Array.new(16) { "Nummer #{it}" })
    allow(EvaluationStatements::ExtractBatch).to receive(:call) do |_phase, sources|
      calls << sources.size
      calls.one? ? fail_reading(sources) : sources.each { finish_reading(it) }.any?
    end

    run!

    expect(phase.reload).to be_evaluation_statements_completed
    expect(phase.evaluation_sources.failed.count).to eq(15)
  end

  it "records an unexpected error on the phase and raises it" do
    allow(EvaluationStatements::CollectSources).to receive(:call).and_raise(ActiveRecord::StatementInvalid)

    expect { run! }.to raise_error(ActiveRecord::StatementInvalid)
    expect(phase.reload).to be_evaluation_statements_failed
  end

  it "makes no call when the evaluation was switched off in the meantime" do
    proposals("Eins")
    claim!
    allow(EvaluationStatements).to receive(:available?).and_return(false)

    EvaluationStatements::ExtractJob.perform_now(phase.id, "run")

    expect(calls).to be_empty
    expect(phase.reload).to be_evaluation_statements_failed
  end

  it "ignores a phase that was deleted in the meantime" do
    expect { EvaluationStatements::ExtractJob.perform_now(0, "run") }.not_to raise_error
    expect(EvaluationStatements::ExtractJob.max_run_time).to eq(Ai::Settings::JOB_MAX_RUN_TIME)
  end
end
