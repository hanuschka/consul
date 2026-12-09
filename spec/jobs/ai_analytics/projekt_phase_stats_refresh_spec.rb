require "rails_helper"

describe AiAnalytics::ProjektPhaseStatsRefresh do
  let(:projekt_phase) { create(:proposal_phase) }
  let(:stats) { { summary: "Zusammenfassung", tone_of_participation: "sachlich" } }

  before do
    allow(AiAnalytics::GenerateAllStats).to receive(:call).and_return(stats)
  end

  it "generates the stats for the phase" do
    described_class.perform_now(projekt_phase.id)

    expect(AiAnalytics::GenerateAllStats).to have_received(:call).with(projekt_phase)
  end

  it "marks the phase as processing while the stats are generated" do
    statuses = []
    allow(AiAnalytics::GenerateAllStats).to receive(:call) do |phase|
      statuses << ProjektPhase.find(phase.id).ai_stats_refresh_status
      stats
    end

    described_class.perform_now(projekt_phase.id)

    expect(statuses).to eq ["processing"]
  end

  it "stores the stats, marks the phase as completed and stamps the refresh time" do
    described_class.perform_now(projekt_phase.id)

    projekt_phase.reload
    expect(projekt_phase.ai_stats).to eq("summary" => "Zusammenfassung", "tone_of_participation" => "sachlich")
    expect(projekt_phase.ai_stats_refresh_status).to eq "completed"
    expect(projekt_phase.ai_stats_refreshed_at).to be_within(1.minute).of(Time.current)
  end

  it "marks the phase as failed and re-raises when generating the stats fails" do
    allow(AiAnalytics::GenerateAllStats).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(projekt_phase.id) }.to raise_error(StandardError, "boom")

    projekt_phase.reload
    expect(projekt_phase.ai_stats_refresh_status).to eq "failed"
    expect(projekt_phase.ai_stats_refreshed_at).to be_nil
  end

  it "raises NoMethodError instead of RecordNotFound for a phase that no longer exists" do
    # pins today's behaviour: the rescue calls update on the nil phase and masks the lookup error
    expect { described_class.perform_now(0) }.to raise_error(NoMethodError)

    expect(AiAnalytics::GenerateAllStats).not_to have_received(:call)
  end
end
