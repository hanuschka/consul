require "rails_helper"

# The Mitmachbox phase is the fifth evaluable phase type: its stats come from
# Mitmachbox::EvaluationStats, its answers count in the project totals.
describe ProjektEvaluations::AggregateStatistics do
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:stats) do
    { linked: true, published: true, survey_id: 7, responses_total: 40, responses_device: 30, responses_web: 10,
      places_count: 2, days_count: 3, languages_count: 2, open_text_count: 7 }
  end

  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed) }
  let!(:row) do
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, data: { "stats" => stats.stringify_keys }
    )
  end

  before { allow(Mitmachbox::EvaluationStats).to receive(:call).and_return(stats) }

  it "computes the totals of a list of phase entries" do
    totals = described_class.totals_for([{ stats: stats }, { stats: { unique_participants: 5, comments_count: 2 } }])

    expect(totals).to include(total_participants: 45, total_contributions: 9, phases_count: 2)
  end

  it "registers the collector for the phase type" do
    expect(described_class::PHASE_COLLECTORS["ProjektPhase::MitmachboxPhase"]).to eq(:collect_mitmachbox_stats)
  end

  it "adds a phase entry with the type and the stats" do
    result = described_class.call(projekt)

    entry = result[:phases].first
    expect(result[:phases].size).to eq(1)
    expect(entry[:phase_id]).to eq(phase.id)
    expect(entry[:phase_type]).to eq("ProjektPhase::MitmachboxPhase")
    expect(entry[:stats]).to eq(stats)
  end

  it "reads the stored row at the project level and does not call the platform" do
    described_class.call(projekt)

    expect(Mitmachbox::EvaluationStats).not_to have_received(:call)
  end

  it "reads the platform live for a single phase" do
    described_class.new(projekt).call_for_phase(phase)

    expect(Mitmachbox::EvaluationStats).to have_received(:call).with(phase)
  end

  it "builds the entry of a single phase" do
    entry = described_class.new(projekt).call_for_phase(phase)

    expect(entry[:phase_type]).to eq("ProjektPhase::MitmachboxPhase")
    expect(entry[:stats][:responses_total]).to eq(40)
  end

  it "counts the responses as participants" do
    expect(described_class.call(projekt)[:totals][:total_participants]).to eq(40)
  end

  it "counts the free texts as contributions" do
    expect(described_class.call(projekt)[:totals][:total_contributions]).to eq(7)
  end

  it "counts the phase in the phases count" do
    expect(described_class.call(projekt)[:totals][:phases_count]).to eq(1)
  end

  it "counts a phase without a stored row as zero" do
    row.destroy

    totals = described_class.call(projekt)[:totals]

    expect(totals[:total_participants]).to eq(0)
    expect(totals[:total_contributions]).to eq(0)
  end

  it "adds the responses to those of the other phases" do
    create(:proposal_phase, projekt: projekt, active: true)

    totals = described_class.call(projekt)[:totals]

    expect(totals[:total_participants]).to eq(40)
    expect(totals[:phases_count]).to eq(2)
  end
end
